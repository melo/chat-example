# Chat Application

A real-time peer-to-peer chat application built with Perl and Mojolicious, featuring WebSocket connections and an interactive terminal-based CLI.

## Overview

This is a distributed chat system where each instance acts as both a client and a server. Users can:

- Accept incoming WebSocket connections from other chat instances
- Initiate outgoing connections to other chat instances
- Send messages through an interactive terminal interface
- Broadcast messages to all connected peers

The application provides a terminal-based interface with real-time message broadcasting across all active connections.

## Architecture

The application follows a modular architecture with clear separation of concerns:

```
┌────────────────────────────────────────────────────────┐
│                      My::App                           │
│                   (Main Application)                   │
│      Orchestrates startup and lifecycle management     │
└──────────────┬──────────────┬─────────────┬────────────┘
               │              │             │
        ┌──────▼─────┐ ┌──────▼──────┐ ┌────▼─────────┐
        │  CLIMgr    │ │ WebsocketMgr│ │  ChatMgr     │
        │ (Terminal  │ │ (WebSocket  │ │  (Business   │
        │  UI)       │ │  Transport) │ │   Logic)     │
        └──────┬─────┘ └──────┬──────┘ └──────┬───────┘
               │              │               │
               └──────────────┼───────────────┘
                              │
                       ┌──────▼──────┐
                       │ Connection  │
                       │   (Wrapper) │
                       └─────────────┘
```

## Module Descriptions

### [My::App](lib/My/App.pm)

**Role**: Main application entry point and lifecycle coordinator

**Responsibilities**:

- Inherits from `Mojolicious` framework
- Creates singleton instances of all manager components
- Starts managers in correct order: CLI → WebSocket → Chat
- Sets up event handling for graceful shutdown
- Configures Mojolicious routes and settings

**Key Methods**:

- `startup($self)`: Initializes and wires together all components

**Lifecycle Flow**:

1. Creates singletons: CLIMgr, WebsocketMgr, ChatMgr
2. Starts each manager with proper dependencies
3. Listens for CLI stop event to trigger graceful shutdown
4. Terminates process on CTRL-C/CTRL-D

### [My::CLIMgr](lib/My/CLIMgr.pm)

**Role**: Terminal interface and user input handling

**Responsibilities**:

- Manages raw terminal mode for character-by-character input
- Draws and updates the command prompt
- Handles special key combinations (CTRL-C, CTRL-D, backspace)
- Emits `line` events when user enters complete input
- Emits `stopped` event when user exits

**Key Features**:

- Uses `Term::ReadKey` for raw terminal mode (ReadMode 4)
- Integrates with Mojo::IOLoop reactor for non-blocking input
- ANSI escape codes for terminal control (clearing lines)
- Automatic terminal cleanup on exit (END block)

**Event Emissions**:

- `line` → fired when user presses Enter with input
- `input` → fired on every input character
- `stopped` → fired when user exits (CTRL-C/CTRL-D)

**Terminal States**:

- **enable**: Sets ReadMode 4 (raw mode, no echo)
- **disable**: Returns to normal mode
- **off**: Force disable (used in END block)

### [My::WebsocketMgr](lib/My/WebsocketMgr.pm)

**Role**: WebSocket connection management (server and client)

**Responsibilities**:

- **Server Side**: Sets up WebSocket endpoint at `/chat/v1`
- **Client Side**: Creates outbound WebSocket connections
- Maintains registry of active connections
- Emits events when connections are established or closed
- Handles connection cleanup on shutdown

**Key Methods**:

- `start($app)`: Sets up routes and WebSocket server endpoint
- `create_connection($host, $cb)`: Initiates outbound WebSocket connection
- `register($tx)`: Adds connection to registry and sets up cleanup handlers
- `connections()`: Returns list of active connections
- `stop()`: Gracefully closes all connections

**WebSocket Endpoint**: `/chat/v1`

- Protocol auto-selection: `ws://` for localhost, `wss://` for remote

**Connection Registry**:

- Tracks all active WebSocket transactions
- Auto-cleanup on connection finish event
- Supports graceful shutdown with custom close code (1001)

### [My::ChatMgr](lib/My/ChatMgr.pm)

**Role**: Core chat business logic and message routing

**Responsibilities**:

- Coordinates between CLI input and WebSocket connections
- Manages connection lifecycle (add/remove)
- Routes messages between connections
- Implements broadcast with optional filtering
- Handles slash commands from CLI

**Key Methods**:

- `start($app, $conn_mgr, $cli_mgr)`: Wires up event subscriptions
- `add_connection($handle, $outbound_host)`: Creates new Connection wrapper
- `remove_connection($conn, $code, $reason)`: Cleanup on disconnect
- `broadcast_message($msg, $filters)`: Send to all matching connections
- `process_cli_line($line)`: Handle user input (commands or messages)
- `process_incoming_message($conn, $msg)`: Handle received messages

**Singleton Pattern**:

- Uses state variable to ensure only one instance exists
- Prevents duplicate event subscriptions

**Event Subscriptions**:

- Subscribes to `line` events from CLIMgr
- Subscribes to `new_connection` events from WebsocketMgr
- Auto-cleanup on stop using `_unsubscribe_all()`

**Message Flow**:

1. **Outgoing** (CLI → Network):

   - User types message → CLIMgr emits `line` event
   - ChatMgr receives line → broadcasts to all connections
   - Each Connection sends JSON over WebSocket

2. **Incoming** (Network → CLI):
   - WebSocket receives JSON → fires `json` event
   - ChatMgr processes message → displays in terminal
   - Rebroadcasts to other connections (excluding source)

**Slash Commands**:

- `/c <host>`: Connect to remote chat instance
  - Example: `/c localhost:3000` or `/c example.com`

**Message Filtering**:

- `source_id`: Excludes connection by ID (prevents echo-back)
- Custom filters can match connection properties

**Connection ID Generation**:

- Uses `Session::Token` for unique, random connection IDs

### [My::Connection](lib/My/Connection.pm)

**Role**: Wrapper for individual WebSocket connections

**Responsibilities**:

- Wraps WebSocket handle with metadata
- Provides clean API for sending JSON messages
- Tracks connection state (active/inactive)
- Implements filtering logic for broadcast targeting

**Properties**:

- `id`: Unique connection identifier (from Session::Token)
- `handle`: The underlying WebSocket transaction object
- `outbound_host`: Set if this is an outgoing connection (undef for incoming)
- `is_active`: Boolean connection state flag

**Key Methods**:

- `send($msg)`: Send JSON message over WebSocket
- `matches($filters)`: Check if connection matches filter criteria

**Filter Matching Logic**:

- `source_id`: Special filter - matches when ID does NOT equal value (exclusion)
- Other filters: Match when property exists and equals value
- Returns true if all filters match, false otherwise

## Data Flow

### Starting the Application

```
bin/client.pl → Mojolicious::Commands → My::App::startup()
                                              ↓
                           ┌──────────────────┴───────────────────┐
                           ↓                  ↓                   ↓
                      CLIMgr.start()   WebsocketMgr.start()  ChatMgr.start()
                           ↓                  ↓                   ↓
                    Terminal setup      WebSocket routes    Event subscriptions
```

### Sending a Message

```
User types "Hello" + Enter
         ↓
CLIMgr emits 'line' event
         ↓
ChatMgr.process_cli_line("Hello")
         ↓
ChatMgr.broadcast_message({msg: "Hello"})
         ↓
For each Connection: conn.send({msg: "Hello"})
         ↓
WebSocket transmits JSON: {"msg":"Hello"}
```

### Receiving a Message

```
WebSocket receives JSON: {"msg":"Hi","from":"abc123"}
         ↓
Connection handle fires 'json' event
         ↓
ChatMgr.process_incoming_message(conn, msg)
         ↓
CLIMgr.draw_prompt("** received from 'abc123': Hi")
         ↓
ChatMgr.broadcast_message({msg:"Hi", from:"abc123"}, {source_id: "abc123"})
         ↓
Sent to all connections EXCEPT source
```

### Making an Outbound Connection

```
User types "/c localhost:3000" + Enter
         ↓
ChatMgr.process_cli_line("/c localhost:3000")
         ↓
WebsocketMgr.create_connection("localhost:3000", callback)
         ↓
Mojo::UserAgent.websocket("ws://localhost:3000/chat/v1")
         ↓
On success: ChatMgr.add_connection(handle, "localhost:3000")
         ↓
Connection wrapper created with unique ID
         ↓
CLIMgr.draw_prompt("*** Connected to 'localhost:3000' as 'xyz789'")
```

## Event Flow

The application uses Mojo::EventEmitter pattern extensively:

### CLIMgr Events

- **Emits**: `line`, `input`, `stopped`
- **Used by**: ChatMgr (subscribes to `line`)

### WebsocketMgr Events

- **Emits**: `new_connection`, `connection_closed`
- **Used by**: ChatMgr (subscribes to `new_connection`)

### ChatMgr Events

- **Emits**: `add_connection`, `remove_connection`
- **Used by**: Currently internal only, extensible for monitoring

### Connection Events

- **WebSocket handle events**: `json`, `finish`
- **Used by**: ChatMgr sets up handlers during `add_connection()`

## Message Format

All messages are sent as JSON over WebSocket:

```json
{
  "msg": "The message text",
  "from": "optional_connection_id"
}
```

- `msg`: Required. The text content of the message
- `from`: Optional. ID of the original sender (used for relaying)

## Running the Application

### Using Docker

Build the image:

```bash
docker build -t chat-app .
```

Run an instance:

```bash
docker run -it --rm -p 3000:3000 chat-app
```

### Direct Perl Execution

Install dependencies:

```bash
cpanm --installdeps .
```

Run the application:

```bash
perl bin/client.pl
```

Run with custom logging:

```bash
MOJO_LOG_LEVEL=debug perl bin/client.pl
```

### Available Options

The application uses Mojolicious daemon mode by default. You can pass standard Mojolicious::Command options:

```bash
# Listen on specific port
perl bin/client.pl daemon -l http://*:8080

# Multiple listen addresses
perl bin/client.pl daemon -l http://*:3000 -l https://*:3001
```

## Usage

### Basic Chat Session

1. Start the application - you'll see the prompt: `> `
2. Type a message and press Enter to broadcast to all connections
3. Use `/c <host>` to connect to another chat instance
4. Press CTRL-C or CTRL-D to exit

### Example Session

```
> ** Ready to receive input
> /c localhost:4000
*** Start connection to host: 'localhost:4000'
*** Connected to 'localhost:4000' as 'Tiq3aemohl', start chatting!
> Hello everyone!
** you said to 1 connections: Hello everyone!
** received from 'Tiq3aemohl': Hi there!
>
```

## Dependencies

Core dependencies (from [cpanfile](cpanfile)):

- **Mojolicious**: Web framework and WebSocket support
- **Term::ReadKey**: Terminal control for CLI
- **Session::Token**: Secure random token generation
- **EV**: High-performance event loop
- **Readonly**: Constant definitions
- **Sub::Name**: Named anonymous subroutines (for debugging)
- **IO::Interactive**: Detect interactive terminal
- **Carp::Always**: Stack traces for debugging

## Design Patterns

### Singleton Pattern

All manager classes ([My::CLIMgr](lib/My/CLIMgr.pm:16-18), [My::WebsocketMgr](lib/My/WebsocketMgr.pm:16-19), [My::ChatMgr](lib/My/ChatMgr.pm:19-22)) use the singleton pattern to ensure only one instance exists per process.

### Event Emitter Pattern

Managers use `Mojo::EventEmitter` for loose coupling and event-driven communication.

### Lifecycle Management

All managers implement `start()` and `stop()` methods for clean initialization and shutdown.

### Subscription Tracking

[ChatMgr](lib/My/ChatMgr.pm:169-187) tracks all event subscriptions to enable clean unsubscription on shutdown.

## Technical Notes

### Terminal Handling

- Uses ReadMode 4 for character-by-character input
- ANSI escape codes for prompt management
- Automatic cleanup via END block

### WebSocket Protocol

- Endpoint: `/chat/v1`
- JSON message format
- Auto-detection of ws:// vs wss://
- Zero inactivity timeout (connections never timeout)

### Connection Management

- Unique IDs via Session::Token
- Registry pattern for tracking active connections
- Graceful shutdown with proper close codes

### Error Handling

- Validation in Connection.send() prevents sending on inactive connections
- WebSocket connection errors passed to callbacks
- Unknown CLI commands logged as warnings

## Future Enhancements

Potential areas for extension:

- Persistent connection history
- User authentication
- Message encryption
- Connection nicknames/aliases
- Multi-room/channel support
- File transfer capabilities
- Message history/replay
