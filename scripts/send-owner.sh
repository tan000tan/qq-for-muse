#!/usr/bin/env bash
# Send stdin text to the bound QQ owner via proactive C2C message.
# 用法：echo "提醒文本" | ./send-owner.sh
# 放在桥目录（默认 ~/workspace/qq-muse-bridge，可用 QQ_BRIDGE_DIR 覆盖）。
# Long text is chunked at 4000 chars. Exit nonzero if any chunk fails.
# 注意：主动推送有平台配额，提醒请合并发送，不要拆条刷屏。
set -uo pipefail
cd "${QQ_BRIDGE_DIR:-$HOME/workspace/qq-muse-bridge}" || exit 1
TARGET=$(.venv/bin/python -c "import json;print(json.load(open('data/owner.json'))['user_openid'])") || exit 1
TEXT=$(cat)
[ -n "$TEXT" ] || exit 0
.venv/bin/python - "$TARGET" "$TEXT" <<'PY'
import subprocess, sys
target, text = sys.argv[1], sys.argv[2]
chunks = [text[i:i+4000] for i in range(0, len(text), 4000)]
for c in chunks:
    r = subprocess.run([".venv/bin/python", "qq_send.py", "--type", "c2c",
                        "--target", target, "--content", c],
                       capture_output=True, text=True, timeout=60)
    print(r.stdout.strip() or r.stderr.strip())
    if r.returncode != 0:
        sys.exit(1)
PY
