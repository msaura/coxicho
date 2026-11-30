# Coxicho

App de ditado por voz para macOS (barra de menu), inspirado em apps de ditado como o Wispr Flow (sem afiliação nem código deles). Segura **Fn**, fala, solta: o texto é transcrito localmente e colado no app em foco. 100% local, sem API paga.

## Comandos
- **Instalar para uso diário: `./build.sh --install`** (app em `/Applications/Coxicho.app`, cache em `~/Library/Caches/Coxicho-build`). Depois: sair do app e `open /Applications/Coxicho.app`.
- Compilar sem instalar: `./build.sh` (gera `Coxicho.app` na pasta do projeto)
- Só checar compilação: `swift build -c release`
- Regerar ícone: `swift tools/make-icon.swift Resources/AppIcon.iconset && iconutil -c icns Resources/AppIcon.iconset -o Resources/AppIcon.icns`
- Testar transcrição sem o app: `.build/release/Coxicho --transcribe a.wav b.wav` (WAV 16 kHz mono float; gere com `say -v Luciana "…" -o x.aiff && afconvert -f WAVE -d LEF32@16000 -c 1 x.aiff x.wav`). `COXICHO_NOSPLIT=1` desliga a divisão por pausas.
- Mudar idiomas sem recompilar: `defaults write com.marcossaura.coxicho languages -array pt en es`

## Arquitetura (Sources/Coxicho)
- `main.swift` / `AppDelegate.swift`: ciclo de vida, menu da barra, status de setup e de permissões, fluxo press → gravar → transcrever → colar.
- `HotkeyMonitor.swift`: Fn global via CGEventTap (precisa de Monitoramento de Entrada).
- `AudioRecorder.swift`: grava o microfone ativo e, se for Bluetooth, também o embutido em paralelo (o do fone às vezes entrega silêncio digital; se vier mudo usa o embutido). `MicCapture` = um dispositivo, Core Audio direto (IOProc) no dispositivo escolhido por `InputDevices.preferred()`, convertido para 16 kHz mono Float32. NÃO usar AVAudioEngine para entrada: ele abre primeiro a entrada padrão (fone Bluetooth), joga o fone no modo chamada e a captura trava. Nunca assumir o formato do microfone.
- `Transcriber.swift`: WhisperKit (modelo `large-v3-v20240930_turbo_632MB`, cache em `~/Library/Application Support/Coxicho/huggingface` (NUNCA em ~/Documents: o iCloud descarrega arquivos de lá e quebra o modelo)). Idiomas limitados a pt/en/es (se o auto-detect escolher outro, refaz com o melhor dos permitidos). O áudio é cortado nas pausas (≥0,36 s, trechos ≥1,5 s) e o idioma é detectado por trecho, porque o Whisper usa UM idioma por janela de 30 s e traduz o resto. Troca de idioma no meio da frase, sem pausa, ainda cai no idioma dominante.
- `InputDevices.swift`: CoreAudio; por padrão segue a entrada ativa do sistema (`micMode` em `defaults`: system (padrão)|auto (evita Bluetooth, usa o embutido)|nome). `Coxicho --audio-devices` mostra qual entrada será usada; `Coxicho --record-test rel.txt` grava 3 s e mede a taxa de amostragem da saída (16 kHz = fone em modo chamada).
- Testar mudança de áudio sem mexer no app instalado: `OUT_APP=/tmp/CoxichoTest.app BUNDLE_ID=com.marcossaura.coxicho.test ./build.sh` e `open -n /tmp/CoxichoTest.app --args --record-test /tmp/rel.txt` (pede permissão de microfone uma vez).
- `LastDictation.swift`: último ditado só em memória + caixinha com botão Copiar (menu "Último ditado…" e ao reabrir o app).
- `TextCleaner.swift`: limpeza local por regex (hesitações, repetições, espaços, maiúscula inicial).
- `TextInserter.swift`: cola via Cmd+V e restaura o clipboard (precisa de Acessibilidade).
- `Overlay.swift`: pílula flutuante com barras de áudio.

## Privacidade (regra do projeto)
- **Nunca gravar em disco o áudio ou o texto dos ditados** (nem log de diagnóstico) sem autorização explícita de quem usa. Só o último ditado, em memória (`LastDictation`). `AudioStats.swift` calcula volume em memória e apaga os arquivos de versões antigas.
- Para depurar áudio, pedir permissão antes, guardar só números (volume/dispositivo), por tempo limitado, e apagar ao terminar.

## Armadilhas conhecidas
- Se o app "não pode ser aberto" ou os fontes aparecem com 0 bytes: a pasta do projeto está numa nuvem em modo somente online (atributo `com.dropbox.placeholder` ou flag `dataless`). Marcar a pasta como disponível offline e reinstalar com `--install`. Nunca deixar o app em uso dentro da pasta sincronizada.
- Assinatura: se existir o certificado "Coxicho Local Signing" (`tools/make-signing-cert.sh`, já criado no Mac do dono em 2026-11-05) o `build.sh` assina com ele e as permissões do macOS PERSISTEM entre builds (requisito = identificador + certificado). Só na primeira instalação com o certificado é preciso conceder tudo. Sem o certificado a assinatura é **ad-hoc** e cada recompilação invalida Microfone, Acessibilidade e Monitoramento de Entrada. Depois de recompilar: `tccutil reset All com.marcossaura.coxicho`, abrir o app, conceder tudo e **reabrir o app** (Acessibilidade só vale após reabrir). O menu mostra "Falta permitir: …".
- Primeira abertura após mudar nome/bundle id recompila o modelo para o Neural Engine (1–3 min, cronômetro no menu).
- Se o app "parar do nada" ou baixar o modelo de novo: o cache do modelo estava em Documents e o iCloud tinha movido arquivos para a nuvem (`find … -flags +dataless`). Hoje o cache fica em Application Support, fora do iCloud.
- Fn precisa estar em "Não fazer nada" em Ajustes > Teclado.
- App só na barra de menu (sem Dock).

## Pendências (ordem sugerida)
1. Formatação de texto: comandos falados ("nova linha", "novo parágrafo", listas) e detecção de enumeração ("primeiro… segundo…").
2. Dicionário pessoal (nomes/termos que o Whisper erra).
3. Janela de configurações (tecla, idioma, modelo, abrir no login).
4. Histórico das últimas transcrições.
5. Limpeza opcional com Claude (API paga, desligada por padrão; só texto, nunca áudio).
6. Modo comando (reescrever texto selecionado).
7. (feito) Certificado de assinatura local estável.

## Histórico
Veja `CHANGELOG.md`. Ao terminar uma mudança, adicione uma linha lá com o motivo.

## Publicação (GitHub)
- Repositório público: https://github.com/msaura/coxicho (branch `main`, remoto `origin` já configurado nesta pasta).
- O `gh` está instalado e logado como `msaura` (token no Chaveiro); `git push` funciona sem pedir login.
- Commits usam o e-mail privado do GitHub (`13965333+msaura@users.noreply.github.com`, já no `git config --global`). Nunca usar o Gmail pessoal: repositório público.
- Fluxo de uma mudança: editar → `swift build -c release` → testar (`--transcribe`) → linha no `CHANGELOG.md` com o motivo → commit → `git push`. Só dar push depois do OK do dono.
- **Antes de QUALQUER push**: rodar `tools/pre-publish-check.sh` (ele bloqueia log, áudio, chaves, e-mail pessoal, tokens, caminhos pessoais). O hook `pre-push` (`tools/install-hooks.sh`, local de cada clone) roda isso sozinho. NUNCA usar `git push --no-verify`. Jamais colocar texto de ditados ou conversas em commits, README ou changelog. Não versionar `.app`, `.build` nem áudios.
- Pasta única do projeto: `Apps/Whisper/Coxicho` (este repositório). O app em uso fica em `/Applications`. Não manter cópias paralelas.
- Ao o dono dizer que a tarefa está concluída: limpar `.build` desnecessário, temporários e duplicatas, deixando só o projeto final.
- O app é só para macOS. Versões Windows/Linux seriam projetos novos (o dono adiou).
