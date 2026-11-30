<p align="center">
  <img src="Resources/preview.png" width="128" alt="Coxicho icon">
</p>

<h1 align="center">Coxicho</h1>

<p align="center">
  Ditado por voz para macOS, <b>100% local</b>: segure uma tecla, fale e o texto aparece onde o cursor estiver.<br>
  Voice dictation for macOS, <b>100% on-device</b>: hold a key, speak, and the text lands wherever your cursor is.
</p>

[Português](#português) · [English](#english)

---

## Português

O Coxicho vive na barra de menu. Você segura **Fn**, fala, solta, e o texto transcrito é colado no app em foco (Notas, navegador, Slack, editor de código, qualquer campo de texto).

- **100% local:** o áudio nunca sai do seu Mac. Sem API, sem conta, sem assinatura, funciona offline.
- **Rápido:** Whisper `large-v3 turbo` rodando no Neural Engine via [WhisperKit](https://github.com/argmaxinc/WhisperKit).
- **Português, inglês e espanhol:** o idioma é detectado por trecho (cortando nas pausas), então dá para alternar entre eles sem o Whisper traduzir tudo para um só. Palavras em inglês no meio de uma frase em português são mantidas.
- **Texto limpo:** remove hesitações ("uh", "hum"), palavras repetidas, ajusta espaços e a maiúscula inicial.
- **Nada se perde:** o último ditado fica no menu ("Último ditado…"), numa caixinha com botão Copiar, mesmo que não houvesse onde colar. Só na memória: o próximo ditado substitui.
- **Seu clipboard é preservado:** o texto é colado com Cmd+V e o que você tinha copiado é restaurado em seguida.

### Requisitos

- macOS 14 (Sonoma) ou mais novo. Recomendado: Mac com Apple Silicon (M1 ou superior).
- Ferramentas de linha de comando do Xcode: `xcode-select --install` (não precisa do Xcode completo).

### Instalação

```bash
git clone https://github.com/msaura/coxicho.git
cd coxicho
./build.sh
open Coxicho.app
```

A primeira compilação baixa as dependências e leva alguns minutos. Para instalar direto em Aplicativos (recomendado se o projeto estiver numa pasta sincronizada na nuvem): `./build.sh --install`.

### Primeira abertura

1. **Aguarde o modelo.** Na primeira vez ele baixa ~600 MB (o menu mostra a porcentagem) e depois otimiza para o seu Mac (cronômetro no menu, 1 a 3 minutos). Isso só acontece uma vez. Quando o menu disser **"Pronto — segure Fn para falar"**, está tudo certo.
2. **Conceda as permissões** que o app pedir: **Microfone**, **Acessibilidade** (para colar o texto) e **Monitoramento de Entrada** (para detectar o Fn). O menu mostra "Falta permitir: …" enquanto faltar alguma.
3. **Feche e abra o app de novo** depois de conceder a Acessibilidade. O macOS só passa a valer essa permissão após reabrir.
4. Em **Ajustes do Sistema > Teclado**, mude *"Pressionar 🌐 para"* para **Não fazer nada**, senão o Fn abre o seletor de emoji.

### Ajustes

Idiomas aceitos (padrão `pt en es`), sem recompilar:

```bash
defaults write com.marcossaura.coxicho languages -array pt en
```

Para o app abrir sozinho: adicione o `Coxicho.app` em *Ajustes do Sistema > Geral > Itens de Início de Sessão*.

### Limitações

- **Troca de idioma no meio da frase, sem pausa,** ainda tende a cair no idioma dominante (limite do Whisper: um idioma por janela de 30 s). Uma micropausa antes de trocar resolve.
- Por padrão o app é **assinado de forma ad-hoc**, então cada recompilação faz o macOS pedir as permissões de novo (rode `tccutil reset All com.marcossaura.coxicho` e conceda de novo). Para evitar isso, rode **uma vez** `./tools/make-signing-cert.sh`: ele cria um certificado local no seu Chaveiro e o `build.sh` passa a assinar com ele, mantendo as permissões entre compilações.
- **Microfone:** o app usa o microfone que estiver ativo no sistema (do Mac, de um fone, USB). Com fone Bluetooth, o fone entra em modo chamada enquanto você fala, o que piora o som dele nesse momento. Para sempre usar o microfone do Mac quando a entrada for Bluetooth: `defaults write com.marcossaura.coxicho micMode -string auto`.
- **Ícone sumiu da barra de menu?** Com a barra cheia ou o notch, o macOS esconde ícones que não cabem. O app continua funcionando: feche alguns apps da barra de menu para o ícone reaparecer.
- Registro local de diagnóstico em `~/Library/Application Support/Coxicho/` (log dos ditados e só o último áudio, que não sai do seu Mac). Desligar: `defaults write com.marcossaura.coxicho debugAudio -bool false`.
- Por isso não há binário pronto para baixar: compile você mesmo.

### Testar sem o app

```bash
say -v Luciana "Olá, isso é um teste." -o t.aiff && afconvert -f WAVE -d LEF32@16000 -c 1 t.aiff t.wav
.build/release/Coxicho --transcribe t.wav
```

### Como funciona

| Arquivo | Função |
|---|---|
| `HotkeyMonitor.swift` | Fn global via CGEventTap |
| `AudioRecorder.swift` | Microfone → 16 kHz mono |
| `Transcriber.swift` | WhisperKit, idiomas por trecho |
| `TextCleaner.swift` | Limpeza por regras |
| `TextInserter.swift` | Cola o texto no app em foco |
| `Overlay.swift` / `AppDelegate.swift` | Pílula flutuante, menu e permissões |

Veja também o [CHANGELOG](CHANGELOG.md).

### Próximos passos

Formatação de listas e parágrafos por comando falado, dicionário pessoal, janela de configurações e histórico. Contribuições são bem-vindas.

---

## English

Coxicho lives in the menu bar. Hold **Fn**, speak, release, and the transcribed text is pasted into the focused app (Notes, browser, Slack, code editor, any text field).

- **Fully on-device:** audio never leaves your Mac. No API, no account, no subscription, works offline.
- **Fast:** Whisper `large-v3 turbo` on the Neural Engine via [WhisperKit](https://github.com/argmaxinc/WhisperKit).
- **Portuguese, English and Spanish:** language is detected per segment (split at pauses), so you can switch between them without Whisper translating everything into one. English words inside a Portuguese sentence are kept.
- **Clean text:** removes fillers ("uh", "hmm"), repeated words, fixes spacing and the leading capital.
- **Nothing gets lost:** the last dictation stays in the menu ("Último ditado…"), in a small box with a Copy button, even if there was nowhere to paste it. Kept in memory only; the next one replaces it.
- **Your clipboard is preserved:** text is pasted with Cmd+V and your previous clipboard is restored.

### Requirements

- macOS 14 (Sonoma) or later. Apple Silicon (M1+) recommended.
- Xcode command line tools: `xcode-select --install` (full Xcode is not required).

### Install

```bash
git clone https://github.com/msaura/coxicho.git
cd coxicho
./build.sh
open Coxicho.app
```

### First launch

1. **Wait for the model.** On first run it downloads ~600 MB (the menu shows the percentage), then optimizes it for your Mac (timer in the menu, 1–3 minutes). One time only. When the menu says **"Pronto — segure Fn para falar"** you are good to go.
2. **Grant the permissions** it asks for: **Microphone**, **Accessibility** (to paste text) and **Input Monitoring** (to detect Fn). The menu shows "Falta permitir: …" while one is missing.
3. **Quit and reopen the app** after granting Accessibility; macOS only applies it on relaunch.
4. In **System Settings > Keyboard**, set *"Press 🌐 to"* to **Do Nothing**, otherwise Fn opens the emoji picker.

### Settings

Allowed languages (default `pt en es`), no rebuild needed:

```bash
defaults write com.marcossaura.coxicho languages -array en es
```

### Limitations

- Switching language **mid-sentence with no pause** still tends to fall back to the dominant language (Whisper uses one language per 30 s window). A short pause before switching fixes it.
- By default the app is **ad-hoc signed**, so every rebuild makes macOS ask for the permissions again (run `tccutil reset All com.marcossaura.coxicho` and grant them again). Run `./tools/make-signing-cert.sh` **once** to create a local certificate in your keychain; `build.sh` then signs with it and the permissions survive rebuilds.
- **Microphone:** it records from whichever input is active in macOS (built-in, headset, USB). With a Bluetooth headset, macOS drops the headset into call mode while you speak, so its sound gets worse for that moment. To always use the Mac's own mic when the input is Bluetooth: `defaults write com.marcossaura.coxicho micMode -string auto`.
- **Menu bar icon missing?** On a crowded menu bar or around the notch macOS hides icons that do not fit. The app keeps working: quit a few menu bar apps and the icon comes back.
- A local diagnostic record lives in `~/Library/Application Support/Coxicho/` (dictation log and only the latest audio, which never leaves your Mac). Turn off: `defaults write com.marcossaura.coxicho debugAudio -bool false`.
- There is no prebuilt binary for the same reason: build it yourself.

---

## Créditos / Credits

- [WhisperKit](https://github.com/argmaxinc/WhisperKit) by Argmax (MIT)
- [Whisper](https://github.com/openai/whisper) by OpenAI (MIT)

Coxicho is an independent project inspired by voice-dictation apps such as Wispr Flow. It is not affiliated with, endorsed by, or derived from any of them, and contains none of their code or assets.

## Licença / License

[MIT](LICENSE)
