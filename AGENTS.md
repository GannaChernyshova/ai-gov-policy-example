# Applying the Mode 1 AI Governance policies from this sandbox

Read `/opt/aig-policies/README.md` and the payloads under `/opt/aig-policies/policies` before deploying.
Write credential-free backups to a new directory under the sandbox user's home.

This is a customer test configuration ("Mode 1"). It replaces the broad
organization network and filesystem policies with a short allowlist. It contains
no team-scoped policies and no MCP (Cedar) policies.

## Target and API

- Require `AIG_ORG` to explicitly select the target organization. “AIG” means AI Governance, not an organization slug. Never infer the organization from the Docker username.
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
2. Apply these two policies, both organization-wide (`scope.teams: []`):

   | Policy payload | Rule payload | Scope |
   | --- | --- | --- |
   | `/opt/aig-policies/policies/mode1-network-policy.json` | `/opt/aig-policies/policies/mode1-network-rules.json` (5 rules) | Organization |
   | `/opt/aig-policies/policies/mode1-filesystem-policy.json` | `/opt/aig-policies/policies/mode1-filesystem-rules.json` (4 rules) | Organization |

   Empty `scope.teams` means organization scope. Scope belongs to the policy, not an individual rule. There is no team to resolve.

3. Reuse an unambiguously matching existing policy (same name and scope) rather than creating duplicates. Compare its full rule contents. Use the documented PATCH endpoints for updates. Preserve unrelated policies and rules; resolve ambiguous matches before editing.
4. For a new policy, POST its creation payload to `/orgs/{org_name}/governance/policies`, then use the returned policy ID and POST each rule object separately to `/orgs/{org_name}/governance/policies/{policy_id}/rules`. Keep network and filesystem rules in separate policies.
5. Do not delete or edit any other policy. Allow rules from different policies combine, so any other organization-scoped network or filesystem policy (for example a previous "Organization Network" or "Organization Filesystem" policy from this kit) widens Mode 1. List each one with its ID, name, scope and rule count in your report, state that it widens Mode 1, and leave removal to the user.
6. Check every response. Record successful policy and rule IDs as work proceeds. If a request fails, inspect current server state before retrying a POST to avoid duplicates. Report partial deployment accurately; never claim that failed operations succeeded.

## Verification and reporting

- Fetch each resulting policy by ID and compare scope, rule contents and counts against the local payloads. Compare semantic fields rather than generated IDs and timestamps.
- Report the target organization, policy IDs, scopes, verified counts, any other organization-scoped network or filesystem policies that widen Mode 1, and any remaining failures. Do not claim successful runtime enforcement based only on API acceptance.
- Policy changes can take up to five minutes to propagate to developer machines.
- Filesystem policies authorize workspace mounts at sandbox creation, so filesystem changes apply at the next sandbox start. Existing sandboxes must be recreated to apply mount changes; do not recreate them without a user request. These rules do not prevent access to `.env` files or `.git` within an allowed mounted workspace.
