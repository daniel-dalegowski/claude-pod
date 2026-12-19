# Records assets/demo.gif. Run on the host, from the repo root, with parrock already built,
# PHALA_AI_API_KEY exported and no container running for /tmp/my-project: vhs assets/demo.tape
Output assets/demo.gif

Set Shell bash
Set Width 1000
Set Height 620
Set FontSize 16
Set Padding 20
Set Framerate 15
Set TypingSpeed 60ms
Set WaitTimeout 120s
Set Theme { "background": "#16161e", "foreground": "#e4e4e4", "cursor": "#e4e4e4", "black": "#16161e", "red": "#ff87af", "green": "#87d787", "yellow": "#d7af5f", "blue": "#87afff", "magenta": "#af87ff", "cyan": "#5fd7ff", "white": "#e4e4e4", "brightBlack": "#6c6c6c", "brightRed": "#ff87af", "brightGreen": "#87d787", "brightYellow": "#d7af5f", "brightBlue": "#87afff", "brightMagenta": "#d787d7", "brightCyan": "#00d7d7", "brightWhite": "#ffffff" }

# A small project with a bug for the agent to fix.
Hide
Type "mkdir -p /tmp/my-project && cd /tmp/my-project" Enter
Type "echo 'def total(prices): return sum(prices[1:])' > cart.py" Enter
Type `printf 'from cart import total\nassert total([5, 10]) == 15\nprint("passed")\n' > test_cart.py` Enter
Type "clear" Enter
Sleep 500ms
Show

Type "parrock" Sleep 400ms Enter
Wait+Screen /Welcome!/
Wait /workspace\$/
Sleep 3s

Type "clear" Enter
Type "ls ~/.ssh   # your keys are not in here" Sleep 400ms Enter
Sleep 2s

Type "ocp" Sleep 400ms Enter
Wait+Screen /gateway verified/
Sleep 1500ms

Type "/models-browser" Sleep 600ms Enter
Wait+Screen /MODEL/
Sleep 2s
Type "deepseek" Sleep 2500ms Enter
# The pick lands in OpenCode's own model picker, which then asks for a reasoning variant.
Wait+Screen /Select model/
Sleep 1500ms
Enter
Wait+Screen /Select variant/
Sleep 1s
Enter
Sleep 1500ms

Type "test_cart.py fails, fix it" Sleep 400ms Enter
# OpenCode adds the elapsed time once the whole response is finished.
Wait+Screen@300s /Build.* [0-9.]+s\b/
Wait+Screen /receipts: [0-9]+ verified(\s|$)/
Sleep 5s

# Clean up off camera.
Hide
Type "/exit" Sleep 400ms Enter
Wait /workspace\$/
Type "exit" Enter
Sleep 1s
Type "parrock --down" Enter
Sleep 3s
