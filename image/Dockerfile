# syntax=docker/dockerfile:1.6
# Imagem oficial da Paperclip + Claude Code e claude-agent-acp nas versões mais recentes,
# mais ferramentas de imagem e vídeo (ffmpeg, ImageMagick, Remotion, Pillow).
# O ACP é exigido pelo engine ACP / Finish setup no sandbox Kubernetes (raiz somente leitura:
# a instalação sob demanda da Paperclip não funciona no pod). O Actions recompila toda semana.
FROM ghcr.io/paperclipai/agent-runtime-claude@sha256:d4ab49c91a4b8534df1561f6d55f47fa11e3013500adf7d3c3f7497e432d446a

ARG CLAUDE_CODE_VERSION=latest
ARG CLAUDE_AGENT_ACP_VERSION=latest

USER root
# jq: the Paperclip skill helper (paperclip-issue-update.sh) needs it to update issues.
RUN apt-get update \
    && apt-get install -y --no-install-recommends jq \
    && rm -rf /var/lib/apt/lists/*
RUN npm install -g --no-fund --no-audit \
      @anthropic-ai/claude-code@${CLAUDE_CODE_VERSION} \
      @agentclientprotocol/claude-agent-acp@${CLAUDE_AGENT_ACP_VERSION} \
    && ln -sf "$(command -v claude)" /usr/bin/claude-code \
    && { chown -R 1000:1000 /usr/lib/node_modules || true; }

# Media tools for image and video agents (the pod root is read-only, so they must be baked in):
# ffmpeg, ImageMagick, rsvg, fonts, the Chromium libraries Remotion needs, and Python imaging libs.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
      ffmpeg imagemagick librsvg2-bin python3-pip \
      fonts-dejavu fonts-liberation fonts-noto-core fonts-noto-color-emoji \
      libnss3 libatk1.0-0 libatk-bridge2.0-0 libcups2 libdrm2 libxkbcommon0 libxcomposite1 \
      libxdamage1 libxfixes3 libxrandr2 libgbm1 libasound2 libpango-1.0-0 libcairo2 \
    && rm -rf /var/lib/apt/lists/*
RUN pip3 install --no-cache-dir pillow imageio numpy scipy resvg-py

# Remotion starter: copy it to the workspace with `novo-video [DIR]` (default /workspace/video), the
# headless browser is already downloaded inside node_modules.
COPY remotion /opt/remotion
COPY --chmod=755 bin/novo-video /usr/local/bin/novo-video
RUN cd /opt/remotion && npm install --no-fund --no-audit && npx remotion browser ensure \
    && chown -R 1000:1000 /opt/remotion
USER 1000:1000

RUN claude --version && claude-code --version && claude-agent-acp --version && jq --version \
    && ffmpeg -hide_banner -version | head -1 && convert -version | head -1 \
    && python3 -c "import PIL, imageio, numpy, scipy, resvg_py" \
    && cd /opt/remotion && npx remotion versions
