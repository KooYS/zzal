<div align="center">

<img src="icons/13-zzal-pencil.png" width="112" alt="The Korean word 짤 scribbled in pencil on paper">

# zzal

**Finds the right reaction image and copies it in one click.**

Because a joke expires in five seconds.

<img src="docs/demo.gif" width="860" alt="Searching for a Korean TV show fills the window with pictures. One click copies one and it is pasted into a chat. A cat from history is dragged into the chat, then a quick drag crops just its eyes, and that is pasted too">

<sub>Search, click, paste. Drag one straight in. Crop just the eyes.<br>The real app and a real search for 무한도전 짤, a Korean TV show with a meme for everything, next to a mock chat. Results are pixelated here because they are not mine to publish. In the app they are sharp.</sub>

</div>

## Why

*Zzal* (짤) is Korean for a reaction image. I send a lot of them, and every one went like this: open a browser, search Google Images, pick one, open it, copy it, go back to the chat, paste. By then the conversation had moved on.

Now it goes like this: `⌥Z`, type, click, `⌘V`.

## What it does

| | |
|---|---|
| **Search** | Google Images results as a plain wall of pictures, nothing else. Scroll for more |
| **Click to copy** | One click, then `⌘V`. The window stays, but the keyboard goes back to your chat |
| **Drag to send** | Or skip the clipboard: drag a picture out of the window and drop it on another app |
| **Drag to crop** | Press the crop button, drag over the part you want and let go. It is already copied, ready for `⌘V` |
| **Reuse** | Everything you used is waiting when you open the window. Star the regulars to keep them on top |
| **GIFs** | Move when you point at them, and keep moving after a crop |

<div align="center">
<img src="docs/search.png" width="270" alt="Search results for a Korean TV show as a wall of pictures, pixelated for this page">
&nbsp;
<img src="docs/history.png" width="270" alt="History as a wall of pictures, with crop, delete and star buttons on one of them">
&nbsp;
<img src="docs/crop.png" width="270" alt="Crop screen with a box dragged around the cat's eyes">

<sub>Search, history, crop</sub>
</div>

| Keys | |
|---|---|
| `⌥Z` | Open, bring to the front, or close |
| `Enter` | Search. With an empty box, go back to history |
| `Esc` | Leave the crop, or close the window |

`⌥Z` taken by another app? Click **짤** in the menu bar and pick a new one. The labels are in Korean.

## Install

You need macOS 14 or later, [Node](https://nodejs.org) 22.6 or later, and Apple's command line tools. Node is only for the build, the finished app does not use it.

```bash
xcode-select --install   # skip this if you already have Xcode
```

```bash
git clone https://github.com/KooYS/zzal.git
cd zzal
./build.sh install
```

This builds the app on your Mac, puts it in `/Applications` and opens it. Look for **짤** in the menu bar.

- It starts at login from then on. Untick **로그인할 때 켜기** in the menu to stop that.
- To update, run `git pull` and `./build.sh install` again. Your history stays.
- To remove it, quit it from the menu, then delete `/Applications/Zzal.app` and `~/Library/Application Support/Zzal`.

## How it works

The screen is TypeScript. Swift does what a web page cannot: the global shortcut, the menu bar, the clipboard, dragging into other apps, and a window that does not steal focus.

```mermaid
flowchart LR
  subgraph web["web/ · TypeScript"]
    UI["Picture wall, crop, toast"]
    P["Google results reader"]
  end
  subgraph mac["*.swift · macOS"]
    S["Shortcut, window, clipboard,<br>drag, history, cutting"]
  end
  UI -- "copy, drag, crop, cut,<br>pin, delete, more" --> S
  S -- "show, more, toast, openCrop" --> UI
  P -- "addresses and sizes" --> S
```

Everything the page sends or receives is typed in one file, [`web/src/bridge.ts`](web/src/bridge.ts).

What happens on a search:

```mermaid
flowchart LR
  A["⌥Z, type, Enter"] --> B["Google Images loads<br>in a hidden web view"]
  B --> C["Read the image addresses<br>out of the page"]
  C --> D["Show them<br>as a wall"]
  D -- click --> E{"Original<br>reachable?"}
  E -- yes --> F["Copy the original"]
  E -- no --> G["Copy Google's<br>smaller version"]
```

<details>
<summary><b>Small decisions</b></summary>

- **A hidden web view instead of an API.** Google's search API is closed to new users. The app loads the ordinary results page and shows only the pictures. If Google asks whether you are human, that page appears so you can answer.
- **The window never takes over.** It is a panel that does not activate the app, so your chat stays the active one. After a copy it also gives up the keyboard.
- **The shape has to match.** Sites that block outside links often answer with a "no hotlinking" picture. If the proportions differ from what Google listed, the app uses Google's copy instead.
- **No accessibility permission.** The app could press `⌘V` for you, but it would need to control your Mac to save one keystroke.
- **History is just a folder.** Each file is named after its contents, so using a picture twice never stores it twice.
- **Not Electron.** It would allow TypeScript everywhere, but it ships a whole browser with the app. This one sits in the menu bar all day, so it uses the web view macOS already has and stays under 1 MB.
- **No UI framework.** It is one wall of pictures and one crop screen, so plain DOM code is enough. Nothing from npm ends up in the app: TypeScript and esbuild only run at build time.

</details>

## Known flaws

- It reads Google's page, so it will break the day Google rearranges it. History keeps working.
- Whether a pasted GIF still moves is up to the app you paste it into.
- Searches go to Google, and originals come straight from the sites that host them, just like in a browser.

## About the pictures

zzal is a personal, non-commercial project. It hosts no pictures: it shows what Google Images finds, and what you use stays on your Mac. The pictures belong to whoever made them, so think before you post one in public.

The doodles on this page were drawn for the demo. If anything here is a problem for you, please [open an issue](https://github.com/KooYS/zzal/issues) and I will take it down.

## Test

```bash
cd web && npm ci && npm test
```

Column layout, crop areas and reading Google's page, without opening anything.

```bash
./build.sh && Zzal.app/Contents/MacOS/Zzal --selftest
```

The whole app. It opens a real window and runs a real search, with its own clipboard and a temporary history.
