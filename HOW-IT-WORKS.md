# How it works

A plain explanation of the moving parts, so you can change the kit without guessing.

## Three actors

```
  you                    Claude Code (the program)                 the model
  ───                    ─────────────────────────                 ─────────
  type a message  ──▶    builds the context:                ──▶    reads the context,
                         CLAUDE.md files, skill list,               answers with text
                         agent list, hook output,                   and/or tool calls
                         the conversation so far
                                                            ◀──    "run Bash: adb install app.apk"
                         runs hooks, then the tool,
                         adds the result to the context     ──▶    reads the result,
                                                                    next tool call or answer
  sees the answer ◀──    no tool call in the answer = the turn is over
```

- **You** talk.
- **Claude Code** is a normal program on your machine. It reads files, runs commands, and runs the hooks. It does exactly what its config says.
- **The model** only sees text and only produces text. It asks Claude Code to run tools. It forgets everything between sessions except what is written in files.

## Memory is files
At the start of a session Claude Code loads:
1. `~/.claude/CLAUDE.md` (how the agent works with you, every app)
2. `CLAUDE.md` in the folder you opened, if there is one
3. The output of the `SessionStart` hook: **your lessons** (`~/.claude/LESSONS.md`, and `.agent/LESSONS.md` in the folder you opened)

Everything else lives in `.agent/qa/`: plans, reports, bugs, screenshots, build files. The agent reads them when a skill tells it to (earlier bugs for the duplicate check, the approved plan for a run, the previous report for round 2).

## Lessons: how the agent gets better
```
you correct it ──▶ catch-corrections.sh notices ("no", "not a bug", "I told you", in English, Russian or Arabic)
                   └─▶ the model fixes the work, then the `lesson` skill writes one line:
                       "- Test Arabic (RTL) first on every changed screen. Check: the first screenshots are the Arabic ones. — tested English only, 2026-12-22"
next session   ──▶ load-lessons.sh puts every line in front of the model before your first message
same mistake   ──▶ the line gets sharper
```
Lessons are personal: each QA engineer teaches their own agent, per app (`.agent/LESSONS.md`) or everywhere (`~/.claude/LESSONS.md`).

## Skills are loaded on demand
Each skill is a folder with a `SKILL.md`. Only its `name` and `description` sit in the context all the time. When your words match a description, the model loads the full file and follows it. So:
- the **description** decides *when* a skill is used; it lists the words QA engineers actually say;
- the **body** decides *how*; it costs context only while it is in use.

| Skill | You say |
|---|---|
| `test-tickets` | "what do I have to test?", "test IOS-480" |
| `get-build` | "install build 3.261217.1", "install this APK" |
| `explore` | "look for bugs in the donations screen" |
| `bug-report` | "write up this bug" |
| `save-flows` | after each run (bugs and main paths), on each new build (runs them first), or "save this as an autotest" |
| `setup-machine` | "prepare my machine" |
| `lesson` | a correction, "remember this", "show my lessons" |

## The qa agent is a clean context
An agent is a second model session with its own instructions (`~/.claude/agents/qa.md`), its own tool list and its own model. The main session sends it a brief; it works in a fresh context and returns only a summary.

```
main session ──"run QA on IOS-480, plan + build file"──▶ qa agent (fresh context, read-only)
             ◀──"FAIL: T4 on Android, shots/T4-android.png"──
```

It runs the approved plan (or "explore", or "verify fix") and has no tracker tools: it cannot post anything. The main session shows you the results and the drafts; posting happens only after your yes.

## Hooks are scripts on events
A hook is a command Claude Code runs when an event happens, whatever the model decides.

| Event | When | This kit |
|---|---|---|
| `SessionStart` | a session starts, resumes, or is cleared/compacted | `load-lessons.sh`: show your lessons |
| `UserPromptSubmit` | you send a message | `catch-corrections.sh`: your message looks like a correction, so remind the model to record a lesson |
| `PreToolUse` (Bash) | before a shell command runs | `block-secrets-and-wipes.sh`: stop `rm -rf` of the home folder or disk, and secret files or values going into git |
| `PreToolUse` (qa agent only) | before the qa agent writes or runs anything | `qa-read-only.sh`: see below |

### The hook that belongs to the qa agent
The `qa` agent registers `qa-read-only.sh` in its own frontmatter, for `Write|Edit|MultiEdit|NotebookEdit|Bash`. It allows installing, running and driving the app and reading anything, and blocks: writes outside `.agent/qa/` (and temp folders), git commands that change a repository, GitHub writes, in-place editors and formatters, and commands that open windows on your screen. That makes the tester read-only in fact, not only in its instructions. It raises the bar rather than being a sandbox, which is why the agent's instructions say the same thing.

### What a hook receives and returns
JSON on stdin: `session_id`, `cwd`, `hook_event_name`, plus `tool_name` and `tool_input` (PreToolUse), `prompt` (UserPromptSubmit), `source` (SessionStart).
```
exit 0                       → allow / carry on. stdout JSON may add text for the model:
                               {"hookSpecificOutput": {"hookEventName": "SessionStart",
                                                       "additionalContext": "..."}}
exit 2 + message on stderr   → block. The tool does not run; the model reads the message and adapts.
```

## A rule is a request, a hook is a law
A line in `CLAUDE.md` is text the model reads and usually follows. A hook runs outside the model: the qa agent cannot edit the app's code whether it remembered the rule or not. Use both: the rule explains *why*, the hook enforces the few things that must never happen.

## Changing the kit
- **Mistake → lesson.** A one-off mistake: just fix it. A mistake that could recur: correct the agent and it records a lesson.
- **A skill** is `skills/<name>/SKILL.md` with `name` and `description` in the frontmatter. The description says what it does and *when to use it*, in the words QA engineers say. Keep the body to numbered, checkable steps.
- **A hook** is a small bash script: read stdin with `jq`, decide, exit. Fail open unless it guards something that cannot be undone, stay fast, and when blocking say what to do instead. Add a case to `tests/test-hooks.sh` and run `bash tests/test-hooks.sh`.
- Reinstall after a change: open Claude Code in this folder and say "install this" again.
