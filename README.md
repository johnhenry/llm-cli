# llm-cli

> Your on-device LLM, everywhere you can type.

A simple, extensible command-line interface for accessing Apple's on-device Foundation Models on macOS 26 (Tahoe).

## Features

- 🔒 **100% Local & Private** - All processing happens on-device
- ⚡ **Fast Streaming** - Real-time token streaming for immediate feedback
- 🛠️ **Tool Calling** - Register custom functions the model can invoke
- 💬 **Interactive Chat** - Persistent conversation history
- 🌐 **HTTP API** - Serve model over localhost for integration
- 📝 **Templates** - Reusable prompt templates
- 🎯 **JSON Output** - Machine-readable responses
- 📂 **File & Stdin Input** - Read prompts from files or pipes
- 🔄 **Session Management** - List and monitor active processes
- 📋 **Model Discovery** - View available models and their capabilities
- 🚫 **Zero Dependencies** - Pure Swift, no external packages

## Installation

```bash
# Clone the repository
git clone <repository-url>
cd llm-cli

# Build the project
swift build -c release

# Create an alias (add to ~/.zshrc or ~/.bashrc)
alias llm="./.build/release/llm"

# Or install to PATH
cp ./.build/release/llm /usr/local/bin/
```

## Quick Start

### List Available Models

```bash
# See what models are available
llm ls
```

### Quick Chat

```bash
# Start chat with default model
llm run

# Start chat with specific model
llm run large
```

### Generate Text

```bash
# Simple generation
llm generate "Explain Swift concurrency in simple terms"

# From a file
llm generate -f prompt.txt

# From stdin (pipe)
echo "What is AI?" | llm generate
cat article.txt | llm generate --template summarize

# Multiline input
llm generate """
Line 1
Line 2
Line 3
"""

# Using a template
llm generate --template summarize "Long text to summarize..."

# JSON output
llm generate --json "Write a haiku about macOS"
```

### Interactive Chat

```bash
# Start chat mode
llm chat

# Chat with larger model
llm chat --model large

# Clear history
llm chat --clear
```

### Session Management

```bash
# View active sessions (chat, serve, and active generate tasks)
llm ps

# Stop a specific session by PID
llm stop 12345

# Stop all server processes
llm stop --servers

# Stop all llm sessions
llm stop --all
```

**Note:** Generate tasks appear in `llm ps` while they're running, but they're typically short-lived (completing in seconds). Chat and server sessions are long-running processes.

### HTTP API Server

```bash
# Start server (default port 8765)
llm serve

# Custom port
llm serve --port 9000

# Test with curl
curl -X POST http://127.0.0.1:8765 \
  -d "Explain quantum computing" \
  -H "Content-Type: text/plain"
```

### Tool Calling

```bash
# List available tools
llm tools --list

# Demonstrate tool usage
llm tools --demo
```

## Commands

| Command | Aliases | Description |
|---------|---------|-------------|
| `run` | - | Quick start chat (optionally with model) |
| `generate` | `gen`, `g` | Generate text from a prompt |
| `chat` | `c` | Interactive conversation mode |
| `ls` | `list` | List available models |
| `ps` | - | Show active model sessions |
| `stop` | - | Stop running sessions |
| `tools` | `t` | Manage and demonstrate tools |
| `serve` | `s` | Start HTTP API server |
| `templates` | - | Manage prompt templates |
| `history` | `hist` | View/clear conversation history |
| `status` | - | Check Foundation Models availability |
| `version` | `-v` | Show version information |
| `help` | `-h` | Show help message |

## Common Options

- `--model, -m <size>` - Model size: `small`, `medium`, `large`
- `--file, -f <path>` - Read prompt from file
- `--json` - Output in JSON format
- `--template, -t <name>` - Use a prompt template
- `--context, -c` - Include conversation history

## Advanced Input Methods

### File Input

Read prompts from files using the `-f` or `--file` flag:

```bash
# Create a prompt file
echo "Explain quantum computing" > prompt.txt

# Use it with generate
llm generate -f prompt.txt

# Works with templates too
llm generate -f article.txt --template summarize
```

### Stdin/Pipe Input

Pipe content directly from other commands:

```bash
# Pipe text
echo "What is Swift?" | llm generate

# Process file contents
cat README.md | llm generate --template summarize

# Chain with other tools
curl https://example.com/article.txt | llm generate "Summarize this:"

# (piped text is added after the prompt; llm reads it until the pipe closes)

# Works with JSON output
echo "Hello world" | llm generate --json
```

**In a loop**, give `llm` its own input. Otherwise the first call reads the rest of the
file that the loop is reading, and the loop stops after one line:

```bash
while read -r line; do
  llm generate "$line" < /dev/null
done < prompts.txt
```

The same goes for a script whose own stdin is a pipe that stays open: add `< /dev/null`
to calls that already have a prompt.

### Multiline Input

Use triple quotes for multiline prompts:

```bash
llm generate """
Please analyze the following:
1. First point
2. Second point
3. Third point
"""
```

## Templates

Templates are stored in `Templates/` directory or can be managed via CLI commands.

### Template Management

```bash
# List all templates
llm templates --list
llm templates  # --list is default

# Create a new template (opens in $EDITOR or nano)
llm templates --add my-template

# View template content
llm templates --view summarize

# Edit existing template
llm templates --edit code-review

# Remove a template
llm templates --remove my-template

# Get help
llm templates --help
```

### Using Templates

```bash
# Use a template with generate
llm generate --template summarize "Long text to summarize..."

# Combine with file input
llm generate -f article.txt --template summarize

# Use with piped input
cat README.md | llm generate --template code-review
```

## Integration Examples

### Python

```python
import subprocess
import json

result = subprocess.run(
    ["llm", "generate", "--json", "Explain AI"],
    capture_output=True,
    text=True
)

data = json.loads(result.stdout)
print(data["text"])
```

### Node.js (using fetch)

```javascript
const response = await fetch("http://127.0.0.1:8765", {
  method: "POST",
  body: "Explain machine learning"
});

const data = await response.json();
console.log(data.text);
```

### Node.js (using CLI)

```javascript
import { execSync } from 'child_process';

const output = execSync('llm generate --json "Write a poem"', {
  encoding: 'utf-8'
});

const result = JSON.parse(output);
console.log(result.text);
```

## JSON Output Format

```json
{
  "tokens": ["Swift", " ", "is", " ", "a", " ", "language", "..."],
  "text": "Swift is a language...",
  "elapsed": 1.42
}
```

## Environment Variables

- `LLM_OUTPUT=json` - Enable JSON output mode globally
- `LLM_MODEL=<size>` - Set default model size (`small`, `medium`, `large`)

**Examples:**
```bash
# Set default model to large
export LLM_MODEL=large
llm chat  # Uses large model

# Enable JSON output by default
export LLM_OUTPUT=json
llm generate "Hello"  # Returns JSON
```

## Model Sizes

| Size | Parameters | Memory | Performance |
|------|-----------|--------|-------------|
| `small` | ~1B | Low | Fast |
| `medium` | ~3B | Moderate | Balanced |
| `large` | ~8B | High | Best Quality |

**Note:** macOS currently offers one on-device model, so every size uses that same model.

## Privacy & Security

- ✅ 100% on-device processing
- ✅ No telemetry or tracking
- ✅ No network calls (unless using Private Cloud Compute)
- ✅ Localhost-only server by default
- ✅ No authentication required for local use

## Architecture

```
llm-cli/
├── Package.swift
├── Sources/llm/
│   ├── main.swift              # Command dispatcher
│   ├── Commands/
│   │   ├── Generate.swift      # Text generation
│   │   ├── Chat.swift          # Interactive chat
│   │   ├── Tools.swift         # Tool management
│   │   ├── Status.swift        # Model availability
│   │   └── Serve.swift         # HTTP server
│   ├── Models/
│   │   └── LLM.swift           # FoundationModels wrapper
│   └── Util/
│       ├── Output.swift        # Output formatting
│       ├── HistoryStore.swift  # Conversation persistence
│       ├── Options.swift       # Shared option parsing
│       ├── Sessions.swift      # Finding and stopping llm processes
│       ├── HTTPRequest.swift   # Request parsing for the server
│       ├── Editor.swift        # Opening templates in $EDITOR
│       └── PromptTemplates.swift
├── Tests/llmTests/             # Run with: swift test
└── Templates/
    ├── summarize.txt
    └── code-review.txt
```

## Requirements

- macOS 26 (Tahoe) or later
- Apple Silicon (M1/M2/M3/M4)
- Swift 6.0 or later

## Future Roadmap

- [ ] `llm tune` - Fine-tuning API (v1.1)
- [ ] `llm eval` - Dataset benchmarking (v1.1)
- [ ] WebSocket support (v1.2)
- [ ] Apple Shortcuts integration (v1.2)
- [ ] JSON Schema validation (v1.3)
- [ ] Plugin system (v1.4)

## Contributing

Contributions are welcome! Please feel free to submit issues or pull requests.

## License

MIT License - See LICENSE file for details

## Author

john@iamjohnhenry.com

---

**Tagline:** *"Your on-device LLM, everywhere you can type."*
