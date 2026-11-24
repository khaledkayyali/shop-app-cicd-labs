#!/bin/bash
# Install Terraform in AWS CloudShell, in your home folder, so it stays between sessions.
# Run:  bash setup-terraform.sh   then:  source ~/.bashrc
set -euo pipefail

case "$(uname -m)" in
  x86_64)  ARCH=amd64 ;;
  aarch64) ARCH=arm64 ;;
  *) echo "Unknown CPU type $(uname -m)"; exit 1 ;;
esac

VERSION=$(curl -s https://checkpoint-api.hashicorp.com/v1/check/terraform | jq -r .current_version)
if [ -z "$VERSION" ] || [ "$VERSION" = "null" ]; then
  echo "Could not find the latest Terraform version. Check your internet connection and try again."
  exit 1
fi

mkdir -p "$HOME/bin"
curl -sSfLo /tmp/terraform.zip "https://releases.hashicorp.com/terraform/${VERSION}/terraform_${VERSION}_linux_${ARCH}.zip"
unzip -o -q /tmp/terraform.zip terraform -d "$HOME/bin"
rm -f /tmp/terraform.zip

# The AWS provider is about 780 MB and CloudShell keeps only 1 GB in your home folder.
# So providers are cached outside home, in /tmp. CloudShell empties /tmp when the
# session ends; `terraform init` downloads them again.
if ! grep -q TF_PLUGIN_CACHE_DIR "$HOME/.bashrc"; then
  cat >> "$HOME/.bashrc" <<'RC'

# Terraform (course setup)
export PATH="$HOME/bin:$PATH"
export TF_PLUGIN_CACHE_DIR=/tmp/terraform-plugins
mkdir -p "$TF_PLUGIN_CACHE_DIR"
RC
fi

"$HOME/bin/terraform" -version
echo
echo "Free space for providers in /tmp:"
df -h /tmp | tail -1
echo
echo "Done. Now run:  source ~/.bashrc"
