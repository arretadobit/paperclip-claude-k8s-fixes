#!/usr/bin/env bash
# Reaplica os ajustes locais que o Claude Code isolado (plugin Kubernetes da Paperclip) precisa.
# Uso: sudo ./apply.sh [patch|image|image-build|all|status]   (padrão: patch)
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
PC_USER="${PC_USER:-paperclip}"
PC_HOME="$(getent passwd "$PC_USER" | cut -d: -f6)"
PLUGIN_DIR="${PLUGIN_DIR:-$PC_HOME/.paperclip/plugins/node_modules/@paperclipai/plugin-kubernetes}"
IMAGE_TAG="${IMAGE_TAG:-ghcr.io/paperclipai/agent-runtime-claude:v1}"
IMAGE_SRC="${IMAGE_SRC:-ghcr.io/arretadobit/agent-runtime-claude:v1}"
CTR="${CTR:-k3s ctr -n k8s.io}"

die() { echo "ERRO: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "rode com sudo"

plugin_version() { node -p "require('$PLUGIN_DIR/package.json').version"; }
patch_file() { echo "$HERE/patches/plugin-kubernetes-$(plugin_version)-pr14769.diff"; }

patch_state() {
  [ -f "$PLUGIN_DIR/package.json" ] || { echo "plugin-ausente"; return; }
  local p; p="$(patch_file)"
  [ -f "$p" ] || { echo "sem-patch-para-$(plugin_version)"; return; }
  if patch -d "$PLUGIN_DIR" -p1 -R --dry-run -s -f < "$p" >/dev/null 2>&1; then echo "aplicado"
  elif patch -d "$PLUGIN_DIR" -p1 --dry-run -s -f < "$p" >/dev/null 2>&1; then echo "pendente"
  else echo "incompativel"; fi
}

image_state() {
  $CTR images ls -q 2>/dev/null | grep -qx "$IMAGE_TAG" || { echo "ausente"; return; }
  $CTR run --rm "$IMAGE_TAG" "acp-check-$$" claude-agent-acp --version >/dev/null 2>&1 && echo "ok" || echo "sem-acp"
}

do_patch() {
  local st; st="$(patch_state)"
  case "$st" in
    aplicado) echo "patch: já aplicado"; return 1 ;;
    pendente)
      cp -p "$PLUGIN_DIR/dist/plugin.js" "$PLUGIN_DIR/dist/plugin.js.bak-pr14769"
      patch -d "$PLUGIN_DIR" -p1 -s < "$(patch_file)"
      node --check "$PLUGIN_DIR/dist/plugin.js" || { cp -p "$PLUGIN_DIR/dist/plugin.js.bak-pr14769" "$PLUGIN_DIR/dist/plugin.js"; die "plugin.js inválido; revertido"; }
      echo "patch: aplicado (backup dist/plugin.js.bak-pr14769)"; return 0 ;;
    plugin-ausente) die "plugin @paperclipai/plugin-kubernetes não instalado; instale pelo dashboard (System plugins) primeiro" ;;
    sem-patch-para-*) die "plugin versão $(plugin_version): sem patch para ela. Veja se a PR #14769 já entrou; se não, gere um novo .diff" ;;
    incompativel) die "o patch não encaixa no plugin $(plugin_version) (código mudou). Veja se a PR #14769 já entrou" ;;
  esac
}

# Só para quem NÃO usa o campo "Image registry" do Environment: baixa a nossa imagem do ghcr
# e dá a ela o nome que o plugin espera. Sem rede para o ghcr, use "image-build" (compila local com buildah).
do_image() {
  if [ "$(image_state)" = ok ]; then echo "imagem: $IMAGE_TAG já tem claude-agent-acp"; return 0; fi
  $CTR images pull --platform linux/amd64 "$IMAGE_SRC" >/dev/null
  $CTR images tag --force "$IMAGE_SRC" "$IMAGE_TAG" >/dev/null
  [ "$(image_state)" = ok ] || die "imagem baixada mas claude-agent-acp não respondeu"
  echo "imagem: $IMAGE_SRC -> $IMAGE_TAG"
}

do_image_build() {
  command -v buildah >/dev/null || die "instale o buildah: apt-get install -y --no-install-recommends buildah netavark crun"
  local tar; tar="$(mktemp -d)/acp.tar"
  buildah build --network host --layers -t localhost/agent-runtime-claude-acp:local "$HERE/image"
  buildah push localhost/agent-runtime-claude-acp:local "oci-archive:$tar:$IMAGE_TAG"
  $CTR images import "$tar"; rm -rf "$(dirname "$tar")"
  [ "$(image_state)" = ok ] || die "imagem importada mas claude-agent-acp não respondeu"
  echo "imagem: compilada e importada como $IMAGE_TAG"
}

restart_paperclip() {
  local uid; uid="$(id -u "$PC_USER")"
  sudo -u "$PC_USER" XDG_RUNTIME_DIR="/run/user/$uid" systemctl --user restart paperclipai.service
  echo "paperclip reiniciado"
}

case "${1:-patch}" in
  status) echo "plugin: $( [ -f "$PLUGIN_DIR/package.json" ] && plugin_version || echo ausente ) | patch: $(patch_state) | imagem: $(image_state)" ;;
  patch)  if do_patch; then restart_paperclip; fi ;;
  image)  do_image ;;
  image-build) do_image_build ;;
  all)    do_image; if do_patch; then restart_paperclip; fi ;;
  *) die "uso: sudo $0 [patch|image|image-build|all|status]" ;;
esac
