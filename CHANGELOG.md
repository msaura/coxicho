# Changelog

Uma linha por mudança, com o motivo.

## 0.1.2 — 2026-10-17

- O texto agora volta para o campo onde o ditado começou: ao apertar o Fn o app guarda o app, a janela e o campo em foco (Acessibilidade); se você mudou de lugar até a transcrição ficar pronta, ele volta ao campo original, cola e devolve você ao que estava fazendo. Antes colava onde o foco estivesse. Desligar: `defaults write com.marcossaura.coxicho restoreFocus -bool false` (cola onde estiver) ou `returnFocus -bool false` (fica no app de destino).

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
