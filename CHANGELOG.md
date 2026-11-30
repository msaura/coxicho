# Changelog

Uma linha por mudança, com o motivo.

## 0.3.1 — 2026-11-30

- Privacidade: removido o registro de diagnóstico que gravava em disco o texto de todos os ditados e o último áudio (ligado por padrão desde 0.1.9). O app não escreve mais áudio nem texto em disco; ao abrir, apaga os arquivos deixados por versões anteriores. Só o último ditado fica em memória.

## 0.3.0 — 2026-11-30

- Último ditado recuperável: quando não havia campo de texto para colar, a transcrição se perdia. Agora o menu tem "Último ditado…" (caixinha com o texto e botão Copiar) e "Copiar último ditado"; abrir o app de novo também mostra a caixinha. Guardado só na memória: cada ditado substitui o anterior e sair do app apaga.
- App "não pode ser aberto": o projeto estava numa pasta sincronizada na nuvem em modo "somente online", que deixou o executável e o código com 0 bytes. Novo `./build.sh --install`: instala em /Applications e mantém o cache de compilação fora da pasta do projeto.

## 0.2.0 — 2026-11-06

- Fone Bluetooth parava de funcionar depois de alguns minutos: o microfone do fone passou a entregar silêncio digital (pico 0,0000, confirmado também num app de teste separado; o microfone do Mac seguia normal), por estado do link Bluetooth e não por bug do app. Agora, quando a entrada ativa é Bluetooth, o app grava também o microfone do Mac em paralelo: usa o áudio do fone se tiver som e, só se ele vier mudo, o do Mac. O `dictations.log` registra qual microfone foi usado. Verificado com o fone entregando zeros: caiu para o microfone do Mac.

## 0.1.9 — 2026-11-06

- Revertido o ícone automático no Dock (0.1.8): o dono prefere só a barra de menu, mesmo com o ícone escondido às vezes. Solução do ícone escondido: liberar espaço na barra de menu.
- Ditado digitando sempre "you": o Whisper inventa "you" quando recebe silêncio. Agora, se o áudio gravado tem pico < 0,004, não é enviado ao Whisper. Novo diagnóstico local: `~/Library/Application Support/Coxicho/dictations.log` (microfone, duração, pico, rms e texto de cada ditado) e `last-recording.wav` (só o último áudio). Desligar: `defaults write com.marcossaura.coxicho debugAudio -bool false`.

- Também descarta frases inventadas pelo Whisper ("you", "thank you", "thanks for watching", "bye") quando o áudio é fraco (pico < 0,03). Confirmado com o fone Beats: captura normal (pico ~0,4) e transcrição correta.

## 0.1.7 — 2026-11-05

- Assinatura estável: certificado local autoassinado "Coxicho Local Signing" (criado por `tools/make-signing-cert.sh`) usado pelo `build.sh` quando existir. O requisito de identidade passa a depender do certificado e não do hash do código, então Microfone/Acessibilidade/Monitoramento de Entrada deixam de ser zerados a cada recompilação. Sem o certificado, continua ad-hoc.

## 0.1.6 — 2026-11-05

- O app usa o microfone que estiver ativo no sistema na hora (Mac, fone, USB), sem escolher nenhum. A regra "usar o microfone do Mac quando a entrada é Bluetooth" virou opcional (`micMode auto`). Validado gravando pelo microfone do fone Beats via Core Audio: 2,8 de 3 s capturados; o fone entra em modo chamada (16 kHz) enquanto grava, o que é inerente ao Bluetooth.

## 0.1.5 — 2026-11-05

- Com fone Bluetooth ligado o app ainda parava de ouvir: o AVAudioEngine sempre abre primeiro a entrada PADRÃO do sistema (o fone), o que já joga o fone no modo chamada (16 kHz) e trava a captura, mesmo pedindo o microfone do Mac depois. A captura foi reescrita direto no Core Audio (IOProc) no dispositivo escolhido, sem tocar no fone. Validado com o fone Beats ligado: gravou 3 s do microfone do MacBook e a saída do fone ficou em 48 kHz antes, durante e depois. Novos diagnósticos: `Coxicho --record-test relatorio.txt` (grava 3 s e mede a taxa do fone). `build.sh` aceita `OUT_APP` e `BUNDLE_ID` para gerar um app de teste separado sem mexer no instalado.

## 0.1.4 — 2026-10-17

- Com fone Bluetooth conectado o app parava de captar: abrir o microfone do fone faz o macOS trocar para o modo chamada (16 kHz) e a captura travava na troca. Agora, se a entrada padrão for Bluetooth, grava pelo microfone do próprio Mac (o fone não muda de modo e o som dele não degrada). Além disso a captura reinicia sozinha se o macOS reconfigurar o áudio no meio da gravação. Ajustável sem recompilar: `defaults write com.marcossaura.coxicho micMode -string auto|system|"Nome"`. Verificação: `Coxicho --audio-devices`.

## 0.1.3 — 2026-10-17

- Corrigido travamento ao começar a gravar ("Input HW format and tap format not matching"): o app assumia um microfone de 44,1 kHz estéreo, mas o microfone ativo era 16 kHz mono (fone Bluetooth em modo chamada). Agora o motor de áudio é criado novo a cada gravação, o tap usa o formato real do microfone e a conversão para 16 kHz mono segue o formato de cada buffer.

## 0.1.2 — 2026-10-17 (revertido)

- Tentativa de voltar ao campo original ao colar (guardar app/janela/campo via Acessibilidade e reativar o app). Revertida: não funcionou nos testes e passou a impedir a gravação depois de trocar de janela. Fica como ideia para investigar de outra forma (ex.: guardar o texto no clipboard/histórico em vez de mover o foco).

## 0.1.1 — 2026-10-17

- Cache do modelo movido de `~/Documents/huggingface` para `~/Library/Application Support/Coxicho/huggingface`: com o iCloud "Desktop & Documents" ligado, o macOS descarregou 29 de 50 arquivos do modelo para a nuvem, o app parou de funcionar e tentava baixar tudo de novo.

## 0.1.0 — 2026-10-16

- Primeira versão: segurar **Fn**, falar, soltar → texto colado no app em foco. Transcrição local com WhisperKit (`large-v3 turbo`), limpeza por regras, pílula flutuante com barras de áudio.
- Ícone de barras de som e ícone de barra de menu em modo template (acompanha o tema claro/escuro).
- Menu mostra o progresso do primeiro uso (download com porcentagem, depois cronômetro de configuração), porque a mensagem fixa "carregando" parecia travada.
- Menu mostra qual permissão falta ("Falta permitir: …") e re-checa a cada 2 s; antes dizia "Pronto" mesmo sem permissão e o Fn não respondia.
- Idiomas limitados a pt/en/es (configurável por `defaults`): o auto-detect do Whisper chegou a escolher árabe.
- Áudio cortado nas pausas e idioma detectado por trecho: o Whisper usa um idioma por janela de 30 s e traduzia espanhol e inglês para português quando misturados. Medido com vozes do macOS (`say`): antes traduzia tudo, depois cada trecho sai no idioma falado, ~+0,3 s por 15 s de áudio.
- Modo de teste `--transcribe` para validar a transcrição sem abrir o app.
