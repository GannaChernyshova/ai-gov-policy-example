# Mode 1 AI Governance policies

This branch (`mode1-test`) is a self-contained `sbx` kit. It applies the Mode 1
network and filesystem policies to a Docker organization through the
[AI Governance API](https://docs.docker.com/reference/api/ai-governance/latest/).

A coding agent in a sandbox reads the payloads in `policies/` and follows
`AGENTS.md` to apply them. Both policies are organization-wide and deny everything
they don't list. See [Policies in this kit](#policies-in-this-kit) at the end for
the full rule list.

## Requirements

- Docker Sandboxes (`sbx` v0.45 or later), signed in.
- Claude Code sign-in for the agent. Use Claude: Mode 1 allows Anthropic but not
  other model providers, so other agents lose model access once the policy takes
  effect.
- `curl` and `jq` on the host.
- An organization access token (OAT) with the scope `scope-governance-policy-write`.
  Use an OAT, not a personal access token. See
  [how to create an OAT](https://docs.docker.com/security/access-tokens/organization-access-tokens/)
  and the [scope reference](https://docs.docker.com/security/access-tokens/reference/).
- Local kits allowed on the host (`sbx settings get kit.allowLocalKits`).

## Apply the policies

### 1. Get the kit

```bash
git clone -b mode1-test https://github.com/GannaChernyshova/ai-gov-policy-example.git
cd ai-gov-policy-example
```

### 2. Give the sandbox a governance token

```bash
export DOCKER_OAT="dckr_oat_..."
./scripts/aig-jwt.sh --set YOUR_DOCKER_ORG aig-policies
```

The script exchanges the OAT for a JWT on the host and stores it as the custom secret
`AIG_DOCKER_JWT` for `hub.docker.com`, scoped to the sandbox named `aig-policies`.
Run it before step 3. The JWT lasts about 10 minutes; see
[Refresh an expired JWT](#refresh-an-expired-jwt).

### 3. Start the sandbox with the kit

```bash
sbx run claude --name aig-policies \
  --kit "$PWD" \
  --kit-arg org=YOUR_DOCKER_ORG
```

- Pass the full path (`"$PWD"`), not `.`. `sbx` takes the kit name from the last path
  component and rejects `.`.
- `org` is required and selects the target organization.
- Starting the sandbox changes nothing by itself.

### 4. Ask the agent to apply the policies

Paste this into the agent:

```text
Apply the included AI Governance policies to the organization in AIG_ORG. Follow the kit's AGENTS.md, back up existing policies before changing them, preserve unrelated policies, and verify the resulting scopes and rules. Report the policy IDs, rule counts, any other organization-scoped network or filesystem policies, and any failures.
```

The agent:

1. Lists and backs up the existing policies.
2. Creates (or reuses a matching) "Mode 1 Network" and "Mode 1 Filesystem" policy,
   both organization-wide, and adds their rules.
3. Fetches both policies back and checks scope, rule contents and counts.
4. Reports any other organization-scoped network or filesystem policy. It does not
   delete them.

### 5. Check the result

- Confirm the report shows both policies at organization scope with 4 rules each.
- **Remove or adjust any other organization-scoped network or filesystem policy the
  agent reports.** Allow rules from every policy combine, so another policy (for
  example an earlier "Organization Network") widens Mode 1.
- Copy the backups out of the sandbox before removing it.
- Wait up to five minutes for the policies to reach developer machines.
  Filesystem rules apply at the next sandbox start, so recreate sandboxes to test
  them.

## Refresh an expired JWT

The JWT expires after about 10 minutes. When the agent's requests return 401, rerun:

```bash
./scripts/aig-jwt.sh --set YOUR_DOCKER_ORG aig-policies
```

The script removes the old secret and recreates it with the same placeholder, so the
running sandbox keeps working without changes.

To have `sbx` refresh the JWT itself, use the script as the secret's command instead.
It runs under `sbx`, so `DOCKER_OAT` must be in the environment of the process that
starts it. Remove any existing `AIG_DOCKER_JWT` secret first
(`sbx secret rm --sandbox aig-policies --placeholder PLACEHOLDER`):

```bash
sbx secret set-custom --sandbox aig-policies --host hub.docker.com \
  --env AIG_DOCKER_JWT --refresh 5m \
  --command "$PWD/scripts/aig-jwt.sh YOUR_DOCKER_ORG"
```

## Troubleshooting

| Symptom | Cause and fix |
| --- | --- |
| `403 token issued from personal access token is not allowed` | A PAT-issued JWT was used. Use an OAT. |
| `403` on `/governance/policies` | The OAT lacks `scope-governance-policy-write`. |
| `401` on `/governance/policies` | The JWT expired. Refresh it as above. |
| `error: custom secret env ... already exists` | Run `aig-jwt.sh --set`, which replaces it. |
| `invalid name "."` from `sbx run` | Pass `--kit "$PWD"`, not `--kit .`. |
| The agent loses model access after deployment | Mode 1 allows only Anthropic. Use the `claude` agent. |

Ask the agent to report the failing method, full URL and status, without headers or
response bodies.

## Policies in this kit

Two policies, both organization-wide (`scope.teams: []`). Anything not listed is
denied.

| Policy | Payload | Rules |
| --- | --- | --- |
| Mode 1 Network | `policies/mode1-network-policy.json` + `policies/mode1-network-rules.json` | 4 |
| Mode 1 Filesystem | `policies/mode1-filesystem-policy.json` + `policies/mode1-filesystem-rules.json` | 4 |

### Mode 1 Network

| Rule | Decision | Allows or denies |
| --- | --- | --- |
| Anthropic (Claude Code) | allow `connect:tcp` | `api.anthropic.com`, `claude.ai`, `claude.com`, `platform.claude.com`, `sso.claude.com` (port 443) |
| Docker Hub governance API | allow `connect:tcp` | `hub.docker.com:443`, so the governance API stays reachable after deployment |
| Documentation read-only | allow `GET`, `HEAD` only | Any path on github.com, raw.githubusercontent.com, stackoverflow.com, docs.oracle.com, docs.spring.io, spring.io, maven.apache.org, developer.mozilla.org, nodejs.org, www.typescriptlang.org, react.dev, docs.python.org, `*.readthedocs.io`, docs.aws.amazon.com, docs.docker.com, learn.microsoft.com, code.claude.com, www.npmjs.com, central.sonatype.com, mvnrepository.com |
| PyPI project pages read-only | allow `GET`, `HEAD` only | `pypi.org/project/**` |

Denied because they aren't listed: package downloads from `registry.npmjs.org`,
`repo1.maven.org`, `repo.maven.apache.org`, `files.pythonhosted.org` and
`pypi.org/simple`, every other host, and `POST`/`PUT`/`PATCH`/`DELETE` to the
documentation hosts.

### Mode 1 Filesystem

| Rule | Decision | Paths (macOS/Linux and Windows) |
| --- | --- | --- |
| Repos read-write | allow `read`, `write` | Each repo under `~/src/` and `~/projects/` (`C:\Users\*\src\*`, `C:\Users\*\projects\*`) and everything inside it |
| Maven cache read | allow `read` | `~/.m2/repository` and everything inside it |
| Maven cache no write | deny `write` | `~/.m2/repository`, so it can only be mounted read-only |
| Deny secrets and home | deny `read`, `write` | `~` itself, `~/.m2`, `~/.m2/settings.xml`, `~/.npmrc`, `~/.ssh`, `~/.aws`, `~/.kube` (and the `C:\Users\*` equivalents) |

### Limits to know

- `raw.githubusercontent.com` and `nodejs.org` serve files over `GET`, so downloads
  from them still work.
- Read-only does not stop data leaving in a `GET` URL or query string to an allowed
  host.
- The documentation rules have no port, so plain-HTTP `GET` on port 80 also matches.
- Filesystem rules authorize whole mounts. A repo mounted read-write has a writable
  `.git`, and `.env` files inside it stay readable. Use clone mode if `.git` must be
  protected.

References: [Kits](https://docs.docker.com/ai/sandboxes/customize/),
[organization access tokens](https://docs.docker.com/security/access-tokens/organization-access-tokens/),
[custom secrets](https://docs.docker.com/ai/sandboxes/configuration/credentials/#custom-secrets).
