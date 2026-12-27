#!/usr/bin/env bash
set -euo pipefail
umask 077
repo=abolhasani1403-lgtm/EAD-HooshKadeh-Quiz
src=$(cd "$(dirname "$0")" && pwd)
cd "$src"
python tools/check_bank.py
gh auth status -h github.com || gh auth login -h github.com -p https -w -s workflow
gh auth setup-git -h github.com
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git clone --branch main --single-branch "https://github.com/$repo.git" "$work/repo"
secrets=$(gh secret list -R "$repo" --json name --jq '.[].name')
if ! grep -Fxq HOOSH_SIGNING <<<"$secrets"; then
  keys="$HOME/.hooshkadeh"
  mkdir -p "$keys"
  chmod 700 "$keys"
  if [[ ! -s "$keys/signing.json" ]]; then
    echo 'No signing key found. A new key cannot update an APK signed by a different key.'
    read -rp 'Type NEW to create a permanent key, or press Enter to stop: ' confirm
    [[ $confirm == NEW ]] || exit 1
    openssl rand -hex 32 > "$work/pass"
    openssl req -new -x509 -newkey rsa:3072 -nodes -days 15000 -sha256 -subj '/CN=HooshKadeh/' -keyout "$work/key" -out "$work/cert"
    openssl pkcs12 -export -name hoosh -inkey "$work/key" -in "$work/cert" -out "$work/store" -passout file:"$work/pass"
    openssl pkcs12 -in "$work/store" -noout -passin file:"$work/pass"
    python - "$work" "$keys/signing.json" <<'PY'
import sys, json, base64, pathlib
root = pathlib.Path(sys.argv[1])
with open(sys.argv[2], 'x') as f:
    json.dump(dict(alias='hoosh', password=(root/'pass').read_text().strip(), store=base64.b64encode((root/'store').read_bytes()).decode()), f)
PY
  fi
  gh secret set HOOSH_SIGNING -R "$repo" < "$keys/signing.json"
  echo "Keep an encrypted backup of $keys/signing.json. Never publish this file."
fi
cd "$work/repo"
cp -R "$src"/. .
git add -- .github/workflows/build-apk.yml .gitignore .nojekyll app build.gradle settings.gradle gradle.properties tools README.md index.html admin.html EAD_HooshKadeh_V2.3.html EAD_HooshKadeh_V2.admin.3.html push-termux.sh
if git diff --cached --quiet; then
  gh workflow run build-apk.yml -R "$repo" --ref main
else
  login=$(gh api user --jq .login)
  git -c user.name="$login" -c user.email="$login@users.noreply.github.com" commit -m 'HooshKadeh 2.3: 600 new questions and signed Android releases'
  git push origin HEAD:main
fi
echo "https://github.com/$repo/actions"
