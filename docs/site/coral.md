# Coral

![Coral voice mode](../../design/mockups/screens/CoralVoice.png)

Coral is Reef's assistant. It works with **any OpenAI-compatible service**: a model on your own computer (Ollama, llama.cpp, LM Studio…) or a cloud service (Groq by default, or any other). It can chat in the Island, run as a full app, talk with you in voice mode, and offer buttons that act on the desktop.

## Setting it up

Open Settings → Coral (`reef settings coral`). For each part (**Chat**, **Listening** and **Speaking**) choose where it runs. Chat can run on **Coral** (Reef's own local AI, on this computer), **Another server** or the **Cloud**; listening and speaking on **This computer** or the **Cloud**.

### Coral, on this computer

Coral comes with Reef: a daemon on `http://127.0.0.1:8098` that runs models with llama.cpp. It starts by itself the first time you chat. Once, build llama.cpp for your GPU and download a model:

```bash
reef coral setup        # CUDA for NVIDIA, Vulkan for AMD and Intel, or the CPU (several minutes)
reef coral tui          # Coral's terminal app: F3 lists the models that fit, with download and load
```

With no model chosen, Coral uses the one that's loaded, or the last one used. Coral can also chat through other services (Groq, OpenRouter, Anthropic, Ollama…): see `coral/README.md` → Providers. `reef coral status` shows what's loaded.

### Another server

Any OpenAI-compatible server on your computer: Ollama (`http://localhost:11434/v1`), LM Studio, a llama.cpp you run yourself. Set its endpoint under "This computer". With no model chosen, Coral uses the server's first one.

### In the cloud

Under "Cloud", set the endpoint and paste your API key. The key is saved to `~/.config/reef/keys/cloud`, readable only by you, and is never shown again (Forget the key removes it). It's passed to `curl` through a pipe, never on the command line. You can instead put the key in an environment variable and give its name (`GROQ_API_KEY` by default).

The defaults point at Groq: `openai/gpt-oss-120b` for chat, `whisper-large-v3-turbo` for listening and Orpheus for speaking. Change any of them.

## Chat in the Island

`Super + C` (until voice is set up), search's "Ask Coral…", or `reef coral ask "…"`. Your questions sit in bubbles on the right; replies stream in on the left in Markdown. Under a reply Coral may offer actions, like "Switch to Neutral". **They only run when you press them**, and "Offer actions" in Settings → Coral turns them off.

While Coral thinks or replies the Island shows it, and an unseen reply waits as a "Replied" activity.

## The Coral app

`Super + Shift + C`, "Coral" in search or the Dock, or `reef coral app`.

- Saved conversations in a sidebar, grouped by date, with search. Double-click or F2 renames one.
- A model menu: Default, or any chat model your service lists.
- **Attachments**: images (for models that can see), text and code files, and PDFs (needs `poppler`). Drop files anywhere on the window.
- Edit a question to ask again from there; Regenerate or Copy a reply. A model's reasoning folds above its answer.
- `Ctrl + N` starts a new conversation; Escape stops a reply.

Conversations are shared between the app, the Island and voice mode, and saved in `~/.local/share/reef/coral/chats.json`.

With Coral on this computer, the app also runs it:

- **Models**: the catalog with what fits your GPU and RAM, how fast each one runs here (measured once you've used it), and the quants to pick from. Download, Load, Unload or delete with one button. A downloaded model's **tune** button opens its settings: **Context** (with where it fits and how fast it runs at that size), **Thinking**, **Creativity** (the temperature), **Memory for the context** (the KV cache: Exact, Balanced or Small), **Longest reply** and extra llama-server options. Context, memory and options apply when the model loads again (**Reload now** while it's loaded); the rest from the next message. The chat's model menu has **Thinking** for the current model and **Model settings…**, which also works for cloud models (thinking effort, creativity, longest reply). The settings are kept in Coral's config, so the terminal app and other clients of the daemon get them too.
- **Images**: a model that can see comes with its mmproj (the part that reads images), downloaded with it. Coral also fetches it for vision models you downloaded before, when the daemon starts or when you load one; reload the model once it's there. `"mmproj": false` in `~/.config/coral/config.json` turns this off.
- **Dashboard**: how fast the loaded model writes and reads, how full the context is, how much of it sits on the GPU and in RAM, and the GPU's load and heat.
- **Working in a folder** (agent mode): press the folder button under the question to give a conversation a folder. Coral can then read, search, edit files and run commands there, and use your MCP servers. It asks before an edit or a command (showing the change) unless you allow edits or everything; the shield button under the question steps through Ask first, Edits allowed, Anything goes and **Allow everything**. Allow everything never asks, not even before using the screen, pointer and keyboard or changing an image workflow: use it only when you're watching, and stop Coral with Super+Shift+Escape.

- **Using the computer** (Settings → Coral → Use the computer, off by default): in any conversation (one without a folder works from your home folder) Coral can also look at the screen and use the pointer and keyboard: take a screenshot, click, drag, scroll, type and press keys, list and focus windows. It asks before every step, even under Anything goes (Allow everything doesn't), showing what it will do ("click at 640, 360", "type: …"); **Allow this for the conversation** stops the asking for that one kind of step. Clicks need `ydotoold`, which Coral starts when it first clicks (`systemctl --user enable --now ydotool` keeps it running). Screenshots go to the model you chose, so with a cloud model they leave this computer. A model that can see images is needed for screenshots; any model can use the window list and the keyboard.
- **While Coral is in control** the screen's edges wave and a small black island says what it's doing ("Clicking in Firefox", "Typing: …"), with **Stop**. `Super + Shift + Escape` stops it at once from anywhere: what it's doing is cut short and anything waiting is refused. When it asks, the question waits on the island too (Don't, Always, Allow), so you needn't switch to Coral. The island and the waves are hidden for the moment each screenshot is taken, so Coral never sees them. Settings → Coral turns the sign and asking on the island off, and puts the island at the top or bottom.

MCP servers use the same file as Claude Code: `~/.config/coral/mcp.json` (Settings → Coral → Edit MCP servers), or a `.mcp.json` in the folder.

```json
{"mcpServers": {
  "fs":  {"command": "npx", "args": ["-y", "@modelcontextprotocol/server-filesystem", "/home/me/code"]},
  "web": {"url": "http://localhost:3000/mcp"}
}}
```

## Dictation

Hold `Super + K` and speak: when you let go, what you said is typed where you were (any app). Tap it instead to keep listening until you tap it again or press Done. `Super + Shift + K` cancels. While it listens, the screen's edges glow and wave in your shell's colors, louder as you speak, and a small black island shows the words so far, the language, and Pause, Cancel and Done.

It listens the way Coral does (Settings → Coral → Listening). **Tidy up with Coral** has Coral's model fix the punctuation and drop the "um"s before it's typed. The waves' colors (the shell's, the wallpaper's or one), thickness, waviness and speed are in Settings → Coral → Edge waves; the same waves show while Coral's voice mode listens and speaks.

## Voice mode

`Super + C`, the Coral tile in the control center, or `reef coral voice`. The Island turns into the Pearl, which pulses as you speak and as Coral answers. Coral stops listening after a pause, writes down what you said, answers, and reads the reply aloud in a voice for the language you used. It then listens a few seconds longer for a follow-up before folding back into the Island.

**Type instead** switches to the chat; **Stop** or Escape cancels.

### Voice on this computer

Coral sets this up by itself: the first time its daemon starts, it builds whisper.cpp for your graphics card, installs piper, and downloads a whisper model (large-v3-turbo), a tiny one for the wake word, and an English and a Spanish voice, all in `~/.local/share/coral` (about 1 GB, no root needed). `coral setup voice` does the same by hand, and fills in anything that's missing.

To use other models, put them in `~/.local/share/coral/voice` (the older `~/.local/share/reef/voice` still works):

- **Whisper**: any `ggml-*.bin` model, for example `ggml-base.bin` from the whisper.cpp project.
- **Piper**: one or more voices, each a `<lang>_<REGION>-<name>-<quality>.onnx` file with its `.onnx.json`, for example `en_US-lessac-medium.onnx`. Add a voice per language you speak.

Settings → Coral lists anything missing; **Look again** checks after you add files. Nothing leaves your computer.

### Voice in the cloud

Set Listening and Speaking to **Cloud**. Your recording and the reply's text go to the cloud service only. Languages the cloud voice doesn't speak fall back to piper.

## The wake word

Say **"Hey Coral"** (or "Oye Coral", "OK Coral", "Hola Coral") to start voice mode hands-free. Anything you say after it in the same breath is the request.

It's **off by default**: turn it on in Settings → Coral → Wake word. It listens on this computer with whisper's tiny model, or in the cloud (each short burst of speech is sent there; Settings says so). It never listens while the screen is locked.

## Privacy

- With everything set to **This computer**, nothing Coral hears or says leaves your machine.
- With a part set to **Cloud**, only that part's data goes to the service you configured, and nowhere else.
