#!/usr/bin/env bash

# Initialization 
set -uo pipefail

fail() {
    printf 'Technical failure: %s\n' "$*" >&2
    exit 2
}

command -v jq >/dev/null ||
    fail "jq is required"

json() {
    jq "$@" | tr -d '\r'
}

analysts=${ANALYST_GROUP:-grp-finance-analysts}

# Load local json or live data
if [[ $# == 1 && $1 != --live ]]; then
    snapshot=$(cat -- "$1") ||
        fail "cannot read fixture"
elif [[ $# == 2 && $1 == --live ]]; then
    command -v databricks >/dev/null ||
        fail "Databricks CLI is required for live mode"
    export MSYS2_ARG_CONV_EXCL='/api/'

    # Retrieve catalog info
    name=$(json -rn --arg n "$2" '$n | @uri') ||
        fail "invalid catalog name"
    base=/api/2.1/unity-catalog
    catalog=$(databricks api get "$base/catalogs/$name") ||
        fail "catalog lookup failed"
    owner=$(json -er '.owner | strings | select(length > 0)' <<<"$catalog") ||
        fail "missing owner"
    kind=$(json -r '.owner_type // empty' <<<"$catalog") ||
        fail "invalid catalog response"

    # Resolve owner type
    if [[ -z $kind ]]; then
        matches=()
        for entry in \
            'users userName USER' \
            'groups displayName GROUP' \
            'service-principals applicationId SERVICE_PRINCIPAL'; do
            read -r resource field type <<<"$entry"
            filter=$(json -rn --arg f "$field" --arg v "$owner" '$f + " eq " + ($v | tojson)') ||
                fail "invalid SCIM filter"
            rows=$(databricks "$resource" list --filter "$filter" -o json) ||
                fail "cannot resolve owner using SCIM"
            count=$(json -er '
                if type == "array" then length else error("invalid SCIM response") end
            ' <<<"$rows") ||
                fail "invalid identity list"

            case $count in
                0) ;;
                1) matches+=("$type") ;;
                *) fail "ambiguous catalog owner" ;;
            esac
        done
        [[ ${#matches[@]} == 1 ]] ||
            fail "unknown or ambiguous catalog owner"
        kind=${matches[0]}
    fi

    # Collect catalog grants
    grants='[]'
    page_path="$base/permissions/catalog/$name?max_results=0"
    declare -A seen_tokens=()
    query=''

    while :; do
        page=$(databricks api get "$page_path$query") ||
            fail "catalog grants lookup failed"
        grants=$(printf '%s\n' "$grants" "$page" | json -cse '
            if length == 2 and (.[1] |
                type == "object" and (has("error_code") | not) and
                ((.privilege_assignments // []) | type == "array"))
            then .[0] + (.[1].privilege_assignments // [])
            else error("invalid grants response")
            end') ||
            fail "invalid grants response"

        token=$(json -r '.next_page_token // "" | @uri' <<<"$page") ||
            fail "invalid grants page token"
        [[ -n $token ]] || break
        [[ -z ${seen_tokens[$token]+seen} ]] ||
            fail "repeated grants page token"
        seen_tokens[$token]=1
        query="&page_token=$token"
    done

    snapshot=$(json -c --arg c "$2" --arg o "$owner" --arg t "$kind" \
        '{catalog:$c,owner:$o,owner_type:$t,grants:.}' <<<"$grants") ||
        fail "invalid live snapshot"
else
    fail "usage: $0 FILE.json | --live CATALOG"
fi

# Validate 
json -es '
    def text: type == "string" and length > 0;
    length == 1 and (.[0] |
        (.catalog | text) and (.owner | text) and
        (.owner_type == "USER" or .owner_type == "GROUP" or .owner_type == "SERVICE_PRINCIPAL") and
        (.grants | type == "array" and all(.[];
            (.principal | text) and (.privileges | type == "array" and all(.[]; text)))))
' <<<"$snapshot" >/dev/null ||
    fail "incomplete or invalid catalog snapshot"

# Evaluate controls
json -r '"Scanning catalog: " + .catalog' <<<"$snapshot" ||
    fail "cannot print catalog"
findings=$(json -r --arg analysts "$analysts" '
    def write_grants($p):
        [.grants[]
         | select((.principal | ascii_downcase) == ($p | ascii_downcase))
         | .privileges[]
         | select(. == "MODIFY" or . == "ALL_PRIVILEGES")]
        | unique[];

    (write_grants("account users") | "[CRITICAL] UC-001: account users has \(.)"),
    (write_grants($analysts) | "[HIGH] UC-002: analyst group has \(.)"),
    if .owner_type == "USER" then "[HIGH] UC-003: catalog is owned by an individual" else empty end
' <<<"$snapshot") ||
    fail "could not evaluate controls"

# Report result
if [[ -n $findings ]]; then
    printf '%s\n' "$findings" 'Result: NON-COMPLIANT'
    exit 1
fi
printf '%s\n' 'Result: COMPLIANT'
