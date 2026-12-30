#!/usr/bin/env bash
set -euo pipefail

root=${1:?Terraform root is required}
base=${2:?Base commit is required}
head=${3:?Head commit is required}
output=${4:?GitHub output file is required}

case "$root" in
  dns|kms|workload-identity) ;;
  *) echo "Unsupported Terraform root: $root" >&2; exit 2 ;;
esac

git cat-file -e "$base^{commit}"
git cat-file -e "$head^{commit}"

diff_file=$(mktemp)
trap 'rm -f "$diff_file"' EXIT
git diff --name-status -z --find-renames "$base...$head" > "$diff_file"

applicable=false
while IFS= read -r -d '' status; do
  case "$status" in
    R*|C*)
      IFS= read -r -d '' old_path
      IFS= read -r -d '' new_path
      paths=("$old_path" "$new_path")
      ;;
    *)
      IFS= read -r -d '' path
      paths=("$path")
      ;;
  esac

  for path in "${paths[@]}"; do
    if [[ "$path" == .github/workflows/* || "$path" == .github/scripts/* ]]; then
      applicable=true
    elif [[ "$path" == "$root/"* && "$path" != "$root/README.md" && "$path" != */README.md ]]; then
      applicable=true
    fi
  done
done < "$diff_file"

echo "applicable=$applicable" >> "$output"
