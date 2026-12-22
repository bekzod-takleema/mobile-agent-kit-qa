---
name: lesson
description: Turn a QA engineer's correction into a lesson the agent follows from then on - one line in .agent/LESSONS.md (this app) or ~/.claude/LESSONS.md (this person, every app), loaded automatically at the start of every session. Use when the person corrects you ("no, that's wrong", "this is intended, not a bug", "I told you", "не так", "это не баг", "غلط"), says "remember this", "always / never do X", "from now on", and when someone asks to see, change or delete their lessons.
---

# Lesson

Every correction is a chance to make the agent better for this person. A lesson recorded today means the same mistake is unlikely tomorrow; after a month the difference is large. Lessons are personal: each QA engineer teaches their own agent.

## 1. Is it a lesson?
Yes, when the mistake could happen again in later testing:
- the person corrected what you did or how you did it, and explained (or it is clear) why: a "bug" that is intended behaviour, the wrong status or team in the tracker, a check done in the wrong order, a wrong expected result;
- the person says "remember", "always", "never", "from now on".

No: a one-off choice for this ticket ("skip the offline row this time"), a typo, something the project's own docs already say (then you broke an existing rule: follow it, no new line). Not a lesson: say nothing about lessons.

## 2. Where it goes
| Lesson is about | File |
|---|---|
| This app: its screens, intended behaviours, test accounts, tracker statuses, release habits | `.agent/LESSONS.md` in this app's QA folder |
| How this person likes to work, in every app | `~/.claude/LESSONS.md` |

Create the file from `~/.claude/templates/LESSONS.md` if it does not exist.

## 3. Write one line
`- <Rule, imperative, specific>. Check: <how to see it was followed>. — <what went wrong>, <yyyy-mm-dd>`

Examples:
- `- <Screen>: <behaviour> is intended (<who decided, or the ticket>); do not report it. Check: no bug about it in the report. — reported intended behaviour as a bug, 2026-12-22`
- `- Test Arabic (RTL) first on every changed screen, then English. Check: the first screenshots of a run are the Arabic ones. — tested English only, 2026-12-22`
- `- Our QA status in Linear is "Ready for QA" (team IOS). Check: the ticket list uses that status. — listed "In Review" tickets, 2026-12-22`

Rules for the line:
- Specific beats general. Not "be careful with RTL", but the screen, the element, the setting.
- In English, whatever language the correction was in, so every model reads it the same way.

## 4. Already there? Sharpen it
Search the file first (`grep -in '<keyword>'`). The same mistake again means the line was not clear enough:
- rewrite it sharper (a concrete trigger, a concrete check) and add `×2`, `×3` to the end;
- at `×3`, propose to the person a check that does not depend on memory, e.g. a saved test or a line in this skill's checklist. Show it; add it only with their OK.

Two lines that say the same thing: merge them. Keep each file under about 60 lines.

## 5. Tell the person
One short line in their language, e.g. "Записал урок: сначала проверяю арабский." Then carry on with the task.

## Show, change, delete
"Show my lessons": print both files. "Forget the lesson about X": delete that line and confirm. "That lesson is wrong": fix it the way the person explains.
