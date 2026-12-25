# paperclip-claude-k8s-fixes

Feito por [arretadobit.com](https://arretadobit.com)

Quer rodar agentes **Claude Code** isolados no Kubernetes com o plugin oficial `@paperclipai/plugin-kubernetes`
(Paperclip 2026.1207.0) e esbarrou em uns erros? A gente também. Este repo junta os remendos que fizeram
funcionar por aqui, enquanto as correções não chegam na Paperclip.

> É temporário: quando o upstream resolver, é só jogar fora. Não temos ligação nenhuma com a Paperclip.

## O que tem aqui

| Remendo | O problema | Quando dá pra apagar |
|---|---|---|
| `patches/…-pr14769.diff` | sem isso o sync falha com "Could not materialize Paperclip-managed Claude config" | quando a PR paperclipai/paperclip#14769 sair |
| `image/Dockerfile` (o Actions publica) | o plugin pede a imagem `ghcr.io/paperclipai/agent-runtime-claude:v1`, que não existe, e o modo ACP precisa do `claude-agent-acp`, que não vem nela | quando a Paperclip publicar a `:v1` com o ACP |
| `k8s/paperclip-rbac.yaml` | não é remendo: são as permissões que a Paperclip precisa no cluster | nunca, é configuração |

## Começando do zero

Você precisa da Paperclip e de um k3s rodando na mesma máquina.

1. **Instale o agent-sandbox** (é ele que cria os pods): `sudo k3s kubectl apply -f` no `manifest.yaml` da
   [release do kubernetes-sigs/agent-sandbox](https://github.com/kubernetes-sigs/agent-sandbox/releases) (testamos a v0.5.6).
2. **Dê permissão pra Paperclip:** `sudo k3s kubectl apply -f k8s/paperclip-rbac.yaml`. Isso cria a conta
   `paperclip-server` com só o que o plugin usa (namespace por empresa, sandboxes, exec nos pods e regras de rede).
   Ela não vira admin do cluster.
3. **Gere o kubeconfig dessa conta.** Rode como root (`sudo -i`); o token não aparece na tela:
   ```sh
   export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
   T=$(kubectl -n paperclip-host get secret paperclip-server-token -o jsonpath='{.data.token}' | base64 -d)
   kubectl config --kubeconfig=paperclip-sa.kubeconfig set-cluster k3s --server=https://127.0.0.1:6443 \
     --certificate-authority=/var/lib/rancher/k3s/server/tls/server-ca.crt --embed-certs
   kubectl config --kubeconfig=paperclip-sa.kubeconfig set-credentials paperclip-server --token="$T"; unset T
   kubectl config --kubeconfig=paperclip-sa.kubeconfig set-context k3s --cluster=k3s --user=paperclip-server
   kubectl config --kubeconfig=paperclip-sa.kubeconfig use-context k3s; chmod 600 paperclip-sa.kubeconfig
   ```
4. **No dashboard:**
   - Settings → Plugins → instale `@paperclipai/plugin-kubernetes`;
   - Settings → Secrets → crie um segredo com o conteúdo desse kubeconfig (depois pode apagar o arquivo);
   - Settings → Environments → novo ambiente: Sandbox / Kubernetes / backend `sandbox-cr`, Kubeconfig = o segredo,
     **Image registry** = `ghcr.io:443/arretadobit` (explico abaixo).
5. **Aplique o patch:** `sudo ./apply.sh` (detalhes abaixo).
6. **Crie o agente Claude Code** usando esse ambiente. O token do Claude vai como segredo, e cola ele em **uma linha só**:
   uma quebra de linha no meio já quebra o login.

## A imagem

Não precisa instalar nada. O GitHub Actions deste repo publica `ghcr.io/arretadobit/agent-runtime-claude:v1`: é a
imagem oficial da Paperclip com o Claude Code e o `claude-agent-acp` sempre na última versão, recompilada toda segunda.

No campo **Image registry**, coloque exatamente `ghcr.io:443/arretadobit`. Parece estranho, mas tem motivo: o campo
exige cara de URL, e `https://…` gera um nome de imagem inválido. Com o `:443` passa na validação e vira
`ghcr.io:443/arretadobit/agent-runtime-claude:v1`, que funciona.

O k3s guarda a imagem baixada e não busca de novo sozinho. Pra pegar a versão nova da semana, apague a antiga
(`sudo k3s ctr -n k8s.io images rm ghcr.io:443/arretadobit/agent-runtime-claude:v1`); o próximo pod baixa a atual.

Prefere não mexer no Image registry? `sudo ./apply.sh image` baixa a nossa imagem e dá a ela o nome que o plugin
espera. Sem acesso ao ghcr, `sudo ./apply.sh image-build` compila localmente (precisa de buildah).


### Ferramentas de imagem e vídeo

A imagem também traz o que um agente precisa para desenhar e editar com código, já que a raiz do pod é só leitura:
ffmpeg, ImageMagick, `rsvg-convert`, Pillow/imageio/numpy/scipy/resvg-py, fontes DejaVu, Liberation e Noto, e um
projeto Remotion pronto em `/opt/remotion`, com o navegador headless já baixado. Para usar:
`novo-video /workspace/video && cd /workspace/video && npx remotion render src/index.ts Hello out/video.mp4` (o `novo-video` copia o projeto; o Claude Code pede aprovação para `cp -a`).

## O patch

Rode no servidor da Paperclip, depois de instalar o plugin Kubernetes:

```sh
sudo ./apply.sh status   # mostra o que falta
sudo ./apply.sh          # aplica o patch e reinicia a Paperclip
```

Pode rodar quantas vezes quiser. Rode de novo sempre que **reinstalar o servidor**, **atualizar a Paperclip** ou
**reinstalar o plugin**, porque qualquer um desses apaga o patch. Se a versão do plugin mudar, o script para e
avisa em vez de forçar um patch que não encaixa.

## Pegadinha que ainda é manual

No "Finish setup" o agente trava pedindo login interativo. A saída: use **Duplicate agent** e trabalhe com a cópia.

## Licença

MIT. O patch e a imagem derivam do código MIT da Paperclip (Copyright (c) Paperclip AI).
