#!/bin/bash
set -euo pipefail

allow_missing=false
if [[ ${1:-} == --allow-missing ]]; then
	allow_missing=true
	shift
fi

if [[ $# -ne 2 ]]; then
	echo "usage: $0 [--allow-missing] APP_A APP_B" >&2
	exit 2
fi

app_a=$1
app_b=$2

if [[ ! -e "$app_a" ]]; then
	echo "error: app artifact not found: $app_a" >&2
	exit 2
fi

if [[ ! -e "$app_b" && ! -L "$app_b" ]]; then
	if [[ $allow_missing == true ]]; then
		echo "No existing app at $app_b; fresh install is allowed."
		exit 0
	fi
	echo "error: app artifact not found: $app_b" >&2
	exit 2
fi

designated_requirement() {
	local app=$1
	local details requirement
	details=$(codesign -d -r- "$app" 2>&1) || {
		echo "error: could not read signature requirement from $app" >&2
		return 1
	}
	requirement=$(printf '%s\n' "$details" | sed -n 's/^designated => //p')
	if [[ -z $requirement ]]; then
		echo "error: no designated requirement found for $app" >&2
		return 1
	fi
	printf '%s' "$requirement"
}

requirement_a=$(designated_requirement "$app_a") || exit 1
requirement_b=$(designated_requirement "$app_b") || exit 1

if ! codesign --verify --strict -R="$requirement_a" "$app_b" >/dev/null 2>&1; then
	echo "error: $app_b does not satisfy the designated requirement of $app_a" >&2
	exit 1
fi
if ! codesign --verify --strict -R="$requirement_b" "$app_a" >/dev/null 2>&1; then
	echo "error: $app_a does not satisfy the designated requirement of $app_b" >&2
	exit 1
fi

echo "Designated requirements match: $app_a <-> $app_b"
