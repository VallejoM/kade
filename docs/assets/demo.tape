# Records docs/assets/demo.gif with vhs (https://github.com/charmbracelet/vhs).
# Run from the repository root after `just up`: vhs docs/assets/demo.tape
# Recorded with vhs v0.12.1, as listed in docs/components.md.
# The GIF must stay under 1 MiB, the limit of the check-added-large-files hook.

Output docs/assets/demo.gif

Require just
Require kubectl

Set Shell bash
Set Theme "GitHub Dark"
Set FontSize 15
Set Width 1000
Set Height 420
Set Padding 20
Set Framerate 12
Set TypingSpeed 60ms
Set WaitTimeout 90s

Hide
Type "export PS1='$ ' && clear"
Enter
Show

Type "just smoke"
Sleep 400ms
Enter
Wait+Screen /all checks passed|check\(s\) failed/
Sleep 4s
