#!/bin/bash

# Get the directory where the script is stored
script_dir=$(dirname "$(readlink -f "$0")")
base_dir="${script_dir}/.."

required_xcode_version=$(<"${base_dir}"/../.xcode-version)
# CI jobs can explicitly select the runner's preinstalled toolchain.
if [[ -n "${CI_XCODE_VERSION:-}" ]]; then
	required_xcode_version="$CI_XCODE_VERSION"
fi
current_xcode_version=$(xcodebuild -version | grep 'Xcode' | cut -d\  -f2)

verlte() { 
	printf '%s\n%s' "$1" "$2" | sort -C -V 
}

verlt() { 
	! verlte "$2" "$1" 
}

if verlt "$current_xcode_version" "$required_xcode_version"; then
	if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then
		echo "warning: Runner Xcode ${current_xcode_version} is older than ${required_xcode_version}; continuing on GitHub-hosted runner."
	else
		echo "error: You are using an outdated version of Xcode. Xcode ${required_xcode_version} is required."
		exit 1
	fi
elif [[ "$current_xcode_version" != "$required_xcode_version" ]]; then
	echo "warning: You are using a newer version of Xcode than required. If it is stable enough please consider updating the .xcode-version file to enforce it on the team."
fi