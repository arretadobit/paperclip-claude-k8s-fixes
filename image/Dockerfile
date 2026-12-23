# syntax=docker/dockerfile:1.6
# Imagem oficial da Paperclip + Claude Code e claude-agent-acp nas versões mais recentes.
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
USER 1000:1000

RUN claude --version && claude-code --version && claude-agent-acp --version && jq --version
