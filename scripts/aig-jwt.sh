#!/bin/bash
# Host-side helper. Exchanges a Docker Hub organization access token (OAT) for a
# short-lived JWT at POST /v2/auth/token, so the OAT never enters the sandbox and the
# sandbox only sees a custom-secret placeholder for the JWT.
#
# Usage:
#   aig-jwt.sh ORG                  print the JWT (for `sbx secret set-custom --command`)
#   aig-jwt.sh --set ORG [SANDBOX]  register the JWT as AIG_DOCKER_JWT with
#                                   `sbx secret set-custom` (SANDBOX defaults to aig-policies)
#
# --set is re-runnable: any existing secret with the fixed placeholder below is
# removed first, then recreated. The placeholder stays the same across refreshes,
# so a running sandbox keeps working without changes.
#
# Token source: the DOCKER_OAT environment variable (export DOCKER_OAT="dckr_oat_...").
# The OAT needs the Group Read and Governance Policy Write scopes. The JWT lives about
# 10 minutes. Requires curl, jq 1.6+ and sbx with `secret set-custom --value-stdin`.
set -euo pipefail

set_secret=false
if [ "${1:-}" = "--set" ]; then
  set_secret=true
  shift
fi
org=${1:?usage: aig-jwt.sh [--set] ORG [SANDBOX]}
sandbox=${2:-aig-policies}
: "${DOCKER_OAT:?export DOCKER_OAT with your organization access token first}"
case $DOCKER_OAT in
  dckr_oat_*) ;;
  *) echo "DOCKER_OAT must be an organization access token (dckr_oat_...)" >&2; exit 1 ;;
esac
export DOCKER_OAT

response=$(mktemp)
trap 'rm -f "$response"' EXIT

# The identifier for an OAT is the organization name. jq reads the OAT from the
# environment and the body goes through stdin, so the OAT never appears in a process
# argument list.
if ! status=$(jq -n --arg identifier "$org" '{identifier: $identifier, secret: $ENV.DOCKER_OAT}' \
  | curl -sS -o "$response" -w '%{http_code}' -X POST https://hub.docker.com/v2/auth/token \
      -H 'Content-Type: application/json' -d @-); then
  echo "aig-jwt: POST https://hub.docker.com/v2/auth/token failed before a response was received" >&2
  exit 1
fi

# Never print the response body: on success it carries the JWT.
case $status in
  200) ;;
  401|403)
    echo "aig-jwt: POST https://hub.docker.com/v2/auth/token returned $status." >&2
    echo "Check that DOCKER_OAT is a valid, unexpired organization access token for '$org'" >&2
    echo "and that ORG is the organization name the token belongs to." >&2
    exit 1 ;;
  *)
    echo "aig-jwt: POST https://hub.docker.com/v2/auth/token returned HTTP $status" >&2
    exit 1 ;;
esac

if ! jwt=$(jq -er .access_token "$response"); then
  echo "aig-jwt: the token response has no access_token" >&2
  exit 1
fi

if ! $set_secret; then
  printf '%s\n' "$jwt"
  exit 0
fi

placeholder=sbx-cs-aig-docker-jwt

# Remove the previous secret, if any. A first run has nothing to delete, which sbx
# reports either as success or as "not found"; any other failure stops the script.
if ! rm_output=$(sbx secret rm --sandbox "$sandbox" --placeholder "$placeholder" -f --no-input 2>&1); then
  case $rm_output in
    *"not found"* | *"Not found"* | *"no secret"* | *"No secret"* | *"no matching"* | *"No matching"*) ;;
    *)
      printf 'aig-jwt: removing the previous AIG_DOCKER_JWT secret failed:\n%s\n' "$rm_output" >&2
      exit 1 ;;
  esac
fi

printf '%s' "$jwt" | sbx secret set-custom --sandbox "$sandbox" --host hub.docker.com \
  --env AIG_DOCKER_JWT --placeholder "$placeholder" --value-stdin
