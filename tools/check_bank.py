from pathlib import Path
import json, re

def load_player_bank():
    p = Path("app/src/player/assets/index.html")
    assert p.exists(), "player index.html not found"
    assert p.read_bytes() == Path("index.html").read_bytes(), "index.html out of sync with player assets"
    txt = p.read_text(encoding="utf-8", errors="ignore")
    m = re.search(r"const\s+QUESTION_TOPICS\s*=\s*(\[.*?\]);", txt, flags=re.S)
    assert m, "QUESTION_TOPICS not found"
    topics = json.loads(m.group(1))
    assert len(topics) > 0, "No topics found"
    return topics

topics = load_player_bank()
print(f"OK: player bank validated ({len(topics)} topics)")

# اطمینان از وجود پنل ادمین جدید
assert Path("app/src/admin/assets/index.html").exists(), "admin index.html not found"
print("OK: admin panel present")
