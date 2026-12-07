# Applying AI Governance policies from this sandbox

Read `/opt/aig-policies/README.md` and the payloads under `/opt/aig-policies/policies` before deploying. All payload paths below are absolute paths inside the sandbox.
Write credential-free backups to a new directory under the sandbox user's home.

## Target and API

- Require `AIG_ORG` to explicitly select the target organization. Use `AIG_TEAM`, defaulting to `aig-demo-team`. “AIG” means AI Governance, not an organization slug. Never infer the organization from the Docker username.
- A request to apply the policies authorizes deployment; do not ask again for routine confirmation. Launching the kit alone does not authorize deployment.
- API base: `https://hub.docker.com/v2`.
- Reference: https://docs.docker.com/reference/api/ai-governance/latest/
- OpenAPI: https://docs.docker.com/reference/api/ai-governance/api.yaml

## Authentication inside the sandbox

`AIG_DOCKER_JWT` holds a custom-secret placeholder, not a real token. The host
exchanged the Docker organization access token for a short-lived JWT and registered it as a custom
secret; the sandbox proxy replaces the placeholder with the real JWT when it
appears in a request header to `hub.docker.com`. Use only available, authorized
credentials. Never print credentials, pass tokens in command arguments, commit
secrets, or ask for secrets in chat.

The governance API requires a JWT, and you already have it: do not call
`/v2/auth/token` and do not look for an access token. Send
`Authorization: Bearer $AIG_DOCKER_JWT` as a header on every request to
`hub.docker.com`, expanding the environment variable in the header itself (for
example `curl -H "Authorization: Bearer $AIG_DOCKER_JWT" ...`). Substitution works
only in headers: never put the variable or its value in a request body, query
string, or URL. The placeholder is expected; do not reject it for lacking a JWT
shape or `dckr_pat_` prefix. Never log request or response bodies that may carry
tokens.

First perform an authenticated
`GET https://hub.docker.com/v2/orgs/{AIG_ORG}/governance/policies`.
If credentials are missing or authentication fails, report the precise blocker
and request secure governance credential configuration. Do not create or change
host secret mappings without a user request. Do not assume Docker Desktop
or GitHub authentication grants governance access. Read structured network errors:
refer pending approvals to the host approval flow and organization policy blocks
to the customer's administrator. Never bypass sandbox network controls.

For a 401, report the exact request method, full URL, and status, without headers
or response bodies. Check that `AIG_DOCKER_JWT` is set (report presence only), that
the request carried `Authorization: Bearer $AIG_DOCKER_JWT` as a header, and that
the custom secret is configured for this sandbox and `hub.docker.com`. The JWT is
short-lived: a 401 after earlier successes means the host-side secret needs to
refresh or be re-registered, which is a host action to request from the user. If a
secret was added after creation, use the documented placeholder setup for an
existing sandbox. Ask for the host's `sbx version` if injection behavior remains
in doubt.

## Deployment procedure

1. Validate all JSON payloads. List existing policies, following `next_page_token` pagination, and fetch their full contents before changing anything. Save a local backup of affected policies without credentials.
2. Resolve the actual ID of the existing selected team (`AIG_TEAM`, default `aig-demo-team`) in the target organization through `GET /orgs/{org_name}/groups` (the Docker Hub teams API), following pagination. Use the returned `uuid`, not the numeric `id`, for governance scope. Confirm the team belongs to this organization. Set the team policy name to `<selected-team> Network Restrictions`. Substitute that UUID for `AIG_DEMO_TEAM_ID` in the submitted payload, leaving the packaged source unchanged. Never submit the placeholder, use the team name as its ID, or silently fall back to organization scope. If the team is missing, report that blocker. If the groups request returns 403 (for example, the token lacks Group Read), report the exact method, URL, and status, ask the user for the team UUID or an organization access token with the Group Read scope, and stop; do not guess the UUID or fall back to organization scope.
3. Apply these eight policies, preserving their scopes:

   | Policy payload | Rule payload | Scope |
   | --- | --- | --- |
   | `/opt/aig-policies/policies/org-network-policy.json` | `/opt/aig-policies/policies/org-network-rules.json` (41 rules) | Organization |
   | `/opt/aig-policies/policies/org-filesystem-policy.json` | `/opt/aig-policies/policies/org-filesystem-rules.json` (6 rules) | Organization |
   | `/opt/aig-policies/policies/aig-demo-team-network-policy.json` | `/opt/aig-policies/policies/aig-demo-team-network-rules.json` (5 rules) | Selected team only (default `aig-demo-team`) |
   | `/opt/aig-policies/policies/mcp-primordial-policy.json` | Cedar text embedded in payload | Organization |
   | `/opt/aig-policies/policies/notion-policy.json` | Cedar text embedded in payload | Organization |
   | `/opt/aig-policies/policies/github-policy.json` | Cedar text embedded in payload | Organization |
   | `/opt/aig-policies/policies/crowdstrike-policy.json` | Cedar text embedded in payload | Organization |
   | `/opt/aig-policies/policies/jira-policy.json` | Cedar text embedded in payload | Organization |

   Empty `scope.teams` means organization scope. Scope belongs to the policy, not an individual rule.

4. Reuse an unambiguously matching existing policy rather than creating duplicates. Compare its scope and full rule contents. Use the documented PATCH endpoints for updates. Preserve unrelated policies and rules; resolve ambiguous matches before editing.
5. For a new policy, POST its creation payload to `/orgs/{org_name}/governance/policies`. For each non-Cedar policy, use the returned policy ID and POST each rule object separately to `/orgs/{org_name}/governance/policies/{policy_id}/rules`. The MCP built-in tools, Notion, GitHub, CrowdStrike and Jira policies already contain their Cedar statements and require no rule POSTs. The MCP built-in tools policy holds the only `invokePrimordial` permit; earlier versions of this kit put that permit inside the GitHub and CrowdStrike policies, so apply it together with those updates to keep gateway tools such as `mcp-add` and `code-mode` working. Keep network and filesystem rules in separate policies.
6. When migrating a previous deployment of this kit, install and verify the team-scoped restrictions before removing their equivalent organization-scoped copies. Do not leave those team restrictions enforced organization-wide. Remove only copies confirmed to belong to the superseded kit deployment; do not delete unrelated policies.
7. Check every response. Record successful policy and rule IDs as work proceeds. If a request fails, inspect current server state before retrying a POST to avoid duplicates. Report partial deployment accurately; never claim that failed operations succeeded.

## Verification and reporting

- Fetch each resulting policy by ID and compare scope, rule contents and counts, or Cedar text/schema URL against the local payloads. Compare semantic fields rather than generated IDs and timestamps.
- Confirm the five team restrictions are scoped to the resolved team and were not accidentally deployed organization-wide.
- Report the target organization, policy IDs, scopes, verified counts, and any remaining failures. Do not claim successful runtime enforcement based only on API acceptance.
- Policy changes can take up to five minutes to propagate to developer machines.
- Filesystem policies authorize workspace mounts at sandbox creation. Existing sandboxes must be recreated to apply mount changes; do not recreate them without a user request. These rules do not prevent access to `.env` files within an allowed mounted workspace.
