#!/usr/bin/env python3
"""lotto-data/당첨번호.txt 자동 갱신 스크립트.
최신 회차를 가져와 기존 마지막 회차 + 1과 같은지 확인한 뒤 한 줄 추가하고 커밋/푸시한다.
토큰은 /home/ubuntu/.gh_pat 파일에서 읽는다.
"""
import json, os, re, subprocess, sys, urllib.request

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(REPO, "당첨번호.txt")
TOKEN_FILE = "/home/ubuntu/.gh_pat"
SOURCE = "https://smok95.github.io/lotto/results/all.json"


def run(*args):
    return subprocess.run(args, cwd=REPO, capture_output=True, text=True)


def main():
    r = run("git", "pull", "--rebase", "-q", "origin", "main")
    if r.returncode:
        print("git pull 실패:", r.stderr); return 1
    lines = [l.strip() for l in open(DATA, encoding="utf-8") if l.strip()]
    last = int(lines[-1].split()[0])
    for l in lines:
        if len(l.split()) != 8:
            print("형식 오류:", l); return 1

    with urllib.request.urlopen(SOURCE, timeout=30) as resp:
        draws = json.load(resp)
    latest = max(draws, key=lambda d: d["draw_no"])["draw_no"]
    print(f"파일 마지막 {last}회 / 소스 최신 {latest}회")
    if latest <= last:
        print("새 회차 없음"); return 0

    added = []
    by_no = {d["draw_no"]: d for d in draws}
    for n in range(last + 1, latest + 1):
        d = by_no[n]
        nums = sorted(d["numbers"])
        if len(set(nums)) != 6 or len(nums) != 6:
            print(f"{n}회 번호 이상", nums); return 1
        bonus = d["bonus_no"]
        if bonus in nums:
            print(f"{n}회 보너스 이상"); return 1
        added.append(f"{n} " + " ".join(f"{x:02d}" for x in nums) + f" {bonus:02d}")

    with open(DATA, "a", encoding="utf-8") as f:
        if lines:
            f.write("\n")
        f.write("\n".join(added) + "\n")

    tok = open(TOKEN_FILE).read().strip()
    run("git", "add", "당첨번호.txt")
    run("git", "-c", "user.email=lottofiler@users.noreply.github.com",
        "-c", "user.name=lottofiler", "commit", "-qm", f"Add draw {last + 1}-{latest}")
    push = run("git", "-c", "credential.helper=", "push", "-q",
               f"https://x-access-token:{tok}@github.com/lottofiler/lotto-data.git", "HEAD:main")
    if push.returncode:
        print("푸시 실패:", push.stderr); return 1
    print("추가됨:", *added, sep="\n"); return 0


if __name__ == "__main__":
    sys.exit(main())
