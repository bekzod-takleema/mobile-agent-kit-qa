#!/bin/bash
# UserPromptSubmit: when the person's message looks like a correction ("no, that's wrong",
# "I told you", "this is not a bug" in English, Russian or Arabic), remind the model to turn it into a lesson once it has
# acted on it (the `lesson` skill). The model decides whether it really is one.
# Never blocks; fails open.
set -u
command -v jq >/dev/null 2>&1 || exit 0

prompt="$(jq -r '.prompt // empty' 2>/dev/null | tr '[:upper:]' '[:lower:]')"
[ -n "$prompt" ] || exit 0

en='(^|[^a-z])(no|nope)[,.!]|wrong|not what i|that.s not|i (told|said|asked)|again[?!]|why (did|do) you|you (forgot|missed|broke|ignored)|stop doing|don.t ever|never do|always do|remember (this|that)|from now on|next time|not a bug|by design|(is|it.s) intended'
ru='не так|неправильн|неверн|ошиб|я же (говорил|сказал|просил)|опять|снова|зачем ты|почему ты|ты (забыл|сломал|пропустил)|не надо|никогда не|всегда |запомни|в следующий раз|впредь|не баг|так задумано'
ar='غلط|خطأ|خطا|قلت لك|ليش|لماذا|مرة ثانية|مرة أخرى|لا تسوي|لا تفعل|دائما|أبدا|تذكر'
printf '%s' "$prompt" | grep -qiE "$en|$ru|$ar" || exit 0

ctx="This message may correct something you did. Act on it first. Then, if it shows a mistake that could happen again in later work (not a one-off choice for this task), use the \`lesson\` skill: add or sharpen one line in .agent/LESSONS.md (this app) or ~/.claude/LESSONS.md (how this person works everywhere), and tell the person in one short line what you recorded, in their language. If it is not a lesson, say nothing about lessons."
jq -cn --arg c "$ctx" '{hookSpecificOutput: {hookEventName: "UserPromptSubmit", additionalContext: $c}}'
exit 0
