<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Vela icon">
</p>

<h1 align="center">Vela</h1>

<p align="center">
  A native macOS app for tracking your stock portfolio with real prices,<br>
  with an optional AI assistant that runs on your own API key.
</p>

---

Vela shows what your stocks and ETFs are worth and how much you have gained, in euros. The first screen stays simple (value, total gain, today's change), and everything else sits behind a **Show more details** button.

> **Status:** beta. Vela is a personal project and is not financial advice.

## Features

- **Overview**: portfolio value, total gain and today's change, with an interactive chart of value against invested capital.
- **Your own stocks**: search any stock or ETF, enter the quantity and purchase date, and Vela fills in that day's real closing price.
- **More details on demand**: allocation, best and worst performers, currency exposure, per-purchase gains, day and 52-week ranges.
- **Holdings table**: sortable columns for price, value, gain, return and weight.
- **Watchlist** and **search** across world markets.
- **Menu bar summary**: today's change at a glance, without opening the app.
- **Euro-based accounting**: purchases and values are converted with the official ECB rate of the relevant day.
- **AI assistant (optional)**: connect Claude, ChatGPT, Gemini, Mistral, Groq, OpenRouter, DeepSeek, Grok, a local Ollama or LM Studio model, or any OpenAI-compatible endpoint. Responses stream in, and you choose the model from a menu.
- **First-launch tutorial** and an optional demo portfolio built from random stocks at real historical prices.

## Privacy

- Your portfolio is stored only on your Mac, in `~/Library/Application Support/Vela`.
- API keys are stored in the macOS Keychain, never in files.
- There are no accounts, analytics or telemetry.
- The AI assistant asks for consent before first use. Sharing portfolio data with the AI is off until you turn it on, and you can preview exactly what will be sent.

## Requirements

- macOS 15 or later
- A Swift 6 toolchain (Xcode, or just the Command Line Tools)

## Build and run

```bash
./scripts/build.sh
open build/Vela.app
```

The script compiles a release build with Swift Package Manager and assembles `build/Vela.app`. The app icon is drawn in code by `scripts/make-icon.swift`.

## Tests

```bash
./scripts/test.sh
```

This runs the streaming-parser tests for the Anthropic and OpenAI-compatible response formats.

## Project layout

| Path | Contents |
|---|---|
| `Sources/Vela/App` | App entry point, window and menu commands |
| `Sources/Vela/Model` | Portfolio store, calculations, formatting |
| `Sources/Vela/Data` | Market data, exchange rates, logos, local storage |
| `Sources/Vela/AI` | Providers, Keychain, streaming client, prompt, chat store |
| `Sources/Vela/Views` | SwiftUI screens and components |
| `Resources` | `Info.plist`, app icon, bundled AI provider logos |
| `scripts` | Build, icon and test scripts |

## Data sources

| Data | Source | Notes |
|---|---|---|
| Prices and search | Yahoo Finance | Unofficial endpoints, rate-limited, fine for personal use. A published product needs a licensed data provider. |
| Exchange rates | [Frankfurter](https://frankfurter.dev) | Official ECB reference rates. |
| Company logos | Elbstream, Financial Modeling Prep | Fetched at runtime and cached locally. |
| AI provider logos | [LobeHub Icons](https://github.com/lobehub/lobe-icons) | Bundled, MIT License. See `Resources/ProviderLogos/NOTICE.txt`. |

Prices can be delayed. Vela is not affiliated with any of these services.

## AI assistant

Claude is called through Anthropic's Messages API. Every other provider is called through the OpenAI-compatible Chat Completions API. You bring your own key, and usage is billed by the provider you choose. Local models through Ollama or LM Studio are free and never leave your Mac.

The built-in instructions tell the assistant to explain your numbers in plain language and not to give personalized investment advice.

## Trademarks

All product names, logos and brands are property of their respective owners. They are used only to identify the services Vela can connect to and do not imply affiliation or endorsement.

## License

MIT. See [LICENSE](LICENSE).
