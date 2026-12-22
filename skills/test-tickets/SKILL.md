---
name: test-tickets
description: For QA engineers - test the tickets waiting for QA in the tracker (Linear first; any tracker with an MCP; or pasted ticket text). Checks the tracker connection and explains how to connect it, lists the tickets ready for QA, asks which to test, turns each ticket into a test plan (acceptance criteria, edge cases, states, variants, nearby features) and asks the QA engineer to approve or change it, gets the build that contains them, runs the plan on the iOS simulator and Android emulator with the qa agent, writes bug reports, and drafts the tracker comment and status change - posted only when the QA engineer says so. Use when QA says "what do I have to test?", "test my tickets", "test the Ready for QA tickets", "test <ticket>".
---

# Test tickets

This is QA work, written for a QA engineer: what to test, how, and what happened. The ticket says what the app must do; the agent checks that the app does it.

Two stops for the person, both short: **which tickets** and **is this the right plan**. Everything else runs without questions.

## 1. The tracker connection
Look for the tracker's tools in this session (Linear: tools whose names start with `mcp__linear` or `mcp__claude_ai_Linear`).

- **Connected:** say which workspace and who is logged in (the "current user" / "me" call), in one line.
- **Not connected:** say so in one line, then give the steps, one at a time:
  1. In a terminal (not inside the agent): `claude mcp add --transport http --scope user linear https://mcp.linear.app/mcp`
  2. Restart the agent, type `/mcp`, choose `linear`, "Authenticate", log in in the browser with your work account.
  3. Say "what do I have to test?" again.

  If the person's Claude account already has the Linear connector on claude.ai, step 1 is not needed: `/mcp` shows it. Until it is connected, the person can paste the ticket text (or a screenshot of it) and everything below works the same, minus reading the ticket and drafting the comment there.
- Other trackers (Jira, YouTrack, GitHub Issues): the same steps with that tracker's MCP server; the rest of this skill does not change.

## 2. Which tickets
1. **Find the QA status.** The project's docs or the person's lessons name it (e.g. "Ready for QA"); else list the team's statuses and pick the one that means "in a build, ready to test".
2. **List** tickets in that status, assigned to this person first, then unassigned ones in their team. One table, highest priority first:

   | # | Ticket | Title | Type | Priority | Platform | In build |
   |---|---|---|---|---|---|---|

   "In build" from the ticket's comments or labels (a build or version mentioned), else "not said".
3. **Ask once:** "Which ones? All / numbers / something else?" Wait for the answer. The person may pick a few, change the order, or name a ticket outside the list. If they named keys in the request ("test <ticket>"), skip the list and confirm those.

## 3. A test plan per ticket
Read each chosen ticket completely: description, acceptance criteria, edge cases, translations, attachments and screenshots, comments (later comments can change what is expected), linked and parent tickets, the design link if any. A bug ticket: steps to reproduce, expected, actual, environment.

Write `.agent/qa/<KEY>/plan.md`:

```
# <KEY> <title>, test plan
Ticket: <link> · type · priority · build to test: <version (build)> · platforms: iOS, Android
What it must do (in one sentence):

| ID | From | Steps | Expected | iOS | Android |
|---|---|---|---|---|---|
| T1 | AC 1 | ... | ... (quoted from the ticket) | | |
| T2 | Edge case 2 | ... | ... | | |
| T3 | State: empty / error / offline | ... | ... | | |
| T4 | Variant: dark, largest text, Arabic (RTL), small screen | ... | ... | | |
| T5 | Nearby: <feature that shares this screen or data> | ... | still works as before | | |
| B1 | Bug ticket: the reported steps | ... | the ticket's expected result | | |

Questions (expected result not stated):
- Q1 <what is unclear> — until answered: <what the agent will treat as expected, and why>
Not testable here: <push, camera, purchases, real-device-only, needs an account we don't have> — manual
```

Rules for the plan:
- **Expected results come from the ticket**, its comments, the design, or how the app already behaves elsewhere. Never invented: an unknown expected result becomes a question, with the assumption stated.
- Every acceptance criterion and every edge case gets at least one row. A bug ticket gets its reproduction row first, run on the build before the fix too if one is installed (to see the bug is really gone, not just not hit).
- Add states and variants the ticket's screens have (empty, loading, error, offline; dark, largest text, Arabic RTL, smallest screen) and one row per nearby feature that shares the screen or data. Keep it proportional: a copy change does not need offline rows.
- Mark what needs a real device, a second account, a payment or real money as manual, never as a step for the agent.

## 4. Approve the plan
Show all plans at once, compact: per ticket the rows (ID, what is checked, expected) and the questions. Ask once: "Test like this? Remove, add or change anything?" Apply what the person says, then start. Their answers to questions go into the plan as settled.

## 5. Get the build
The tickets in one QA status usually share one build. Use `get-build` with the version from the tickets or the person (on iOS the simulator build of the same release tag or branch). Every result names the build it was tested on.

## 5b. Saved tests first
If `.maestro/` has saved tests, run them on this build before the tickets (`save-flows`, "Run the saved tests"). A few minutes, no AI cost; failures are checked as that skill says.

## 6. Run
For each ticket, in the agreed order, hand the `qa` agent the brief "run QA on <KEY>" with the plan path, the build file, and anything the person asked for (a time limit, video, saved tests). It runs every row on both platforms with screenshots and logs, and writes `.agent/qa/<KEY>/report.md` and `bugs/*.md`. Several tickets: run them one after another on the same installed build. Between tickets give a one-line progress note ("<ticket>: 9/9 pass. Starting <ticket>.").

After the last ticket: `save-flows` saves each reproduced bug and each main path walked that has no saved test yet; one line says what was saved.

## 7. Results and the tracker
One table at the end:

| Ticket | Result | Rows | Bugs | Proposed status |
|---|---|---|---|---|
| <ticket 1> | PASS | 9/9 | 0 | <the team's next status after QA> |
| <ticket 2> | FAIL | 6/8 | 2 (BUG-1 major, BUG-2 minor) | <the team's status for a failed ticket> |

For each ticket a **draft comment** for the tracker, in English, ready to post: build tested, platforms, result, the failing rows with steps and expected vs actual, evidence file names, what was not testable and why. Bugs found: a draft new ticket each from `bug-report` (or a draft comment, if the team reopens the same ticket).

Then ask once: "Post the comments and move the statuses?" Only on the person's yes: post the comments, change the statuses, create the bug tickets, each exactly as drafted, and say what was done. Screenshots go to the tracker by hand (the person attaches them), unless the tracker's tools can attach files.

## 8. Lessons
Corrections from the QA engineer ("this is intended, not a bug", "we never test Android for iOS tickets", "our QA status is Ready for QA") are lessons: record them with `lesson` so the next run starts right.
