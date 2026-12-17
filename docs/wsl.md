# WSL files without lost changes

## Short answer

Open projects so that the bottom left corner says `WSL: <distribution>`. The easiest way is the **VS Code (WSL)** shortcut in the Start menu. Do not open `\\wsl$\...` paths or a mapped network drive from VS Code.

There is no timeout to tune: read speed is not the problem.

## What actually happens

PhpStorm runs in Windows and sees the Linux files as a network folder. Change notifications do not reliably get through it, so the editor learns about Pint's work late or only on save, and then asks whose version wins.

```mermaid
flowchart LR
    subgraph W1[Windows]
        P[PhpStorm]
    end
    subgraph L1[WSL]
        F1[(Files)]
        T1[Pint, git] --> F1
    end
    P <-->|"network folder, notifications get lost"| F1
```

VS Code is split in two. Only the window stays in Windows. The server and its extensions run inside WSL and get notifications from the Linux kernel (inotify).

```mermaid
flowchart LR
    subgraph W2[Windows]
        U[VS Code window]
    end
    subgraph L2[WSL]
        S[VS Code Server and extensions]
        F2[(Files)]
        D[PHP and Node containers]
        T2[Pint, git] --> F2
        F2 -->|inotify| S
        S -->|docker exec| D
        D --- F2
    end
    U <-->|"text and commands"| S
```

## The other half of the fix: auto save

Even with instant notifications, a conflict is possible if the file has unsaved edits. That is why `files.autoSave` is set to `onFocusChange`: the file is saved as soon as you leave the editor, for example for the terminal.

```mermaid
sequenceDiagram
    participant You
    participant Editor
    participant File
    participant Pint
    You->>Editor: edit code
    You->>Editor: switch to the terminal
    Editor->>File: save
    You->>Pint: run
    Pint->>File: fix
    File-->>Editor: file changed
    Editor->>Editor: reload without asking
```

`Ctrl+Alt+L` does not touch the disk at all: the text goes to Pint through stdin and comes back to the editor.

You will still be asked about versions if something else (an agent, for example) changes a file while you are typing in it. In that case the question is useful.

## If changes still do not show up

1. Check that the corner of the window says `WSL: <distribution>`.
2. Check the watch limit: `cat /proc/sys/fs/inotify/max_user_watches`. If it is 8192, raise it, for example to 524288.
3. As a last resort, set `"remote.WSL.fileWatcher.polling": true`. This polls files on a timer and loads the CPU.

## Requirements

- **WSL 2** with a distribution that has glibc 2.28 or newer, for example Ubuntu 20.04 and later.
- **Projects live in the Linux file system** (`/home/...`), not in `/mnt/c`: notifications do not work there and reading is slow.
- **`appendWindowsPath = false`** in `/etc/wsl.conf` hides the `code` command from the terminal. The install script adds a link in `~/.local/bin`.

Sources: [VS Code and WSL](https://code.visualstudio.com/docs/remote/wsl), [Linux requirements](https://code.visualstudio.com/docs/remote/linux).
