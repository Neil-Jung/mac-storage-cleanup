# mac-storage-cleanup (macOS 전용)

한국어 | [English](#english)

Mac의 저장 공간이 부족하거나 "시스템 데이터"가 비정상적으로 클 때, 디스크를 실제로 차지하는 것을 찾아 안전한 것만 골라 지우도록 Claude를 안내하는 스킬입니다.

**macOS에서만 동작합니다.** Windows와 Linux에서는 쓸 수 없습니다. 스크립트와 참고표가 macOS의 명령(`diskutil`, `launchctl`, `xcrun simctl` 등)과 폴더 구조(`~/Library`, `/private/var/folders`)를 전제로 합니다.

## 확인한 환경

- macOS 27.0, Xcode 27.2 (Mac 한 대)
- 다른 버전에서는 조사 스크립트가 `!! WARNING` 줄로 알려 주지만, 직접 돌려서 확인한 적은 없습니다.

## 설치

방법 1 — GitHub에서 받기:

```bash
git clone https://github.com/Neil-Jung/mac-storage-cleanup ~/.claude/skills/mac-storage-cleanup
```

방법 2 — `mac-storage-cleanup.skill` 파일로 받은 경우 (zip 형식입니다):

```bash
unzip mac-storage-cleanup.skill -d ~/.claude/skills/
```

설치한 뒤 Claude Code를 새로 시작하고 "맥 저장 공간이 부족해", "시스템 데이터가 너무 커" 같은 말로 요청합니다.

## 하는 일

1. **조사 (읽기 전용)**: 볼륨 실사용량, 큰 폴더, 시뮬레이터, 자동 실행 항목, 오래 떠 있는 프로세스를 훑습니다. 전체 조사는 1~2분 걸립니다.
2. **허수 걸러내기**: APFS 클론과 마운트 지점처럼 크기만 크게 찍히고 실제 공간은 거의 안 쓰는 것을 구분합니다.
3. **분류**: 다시 생기는 캐시, 삭제된 앱의 잔여 데이터, 지금 쓰이는 것, 사용자 데이터로 나눕니다.
4. **승인 후 삭제**: 목록을 보여 주고 승인받은 것만 지웁니다. 지우기 직전에 검사 스크립트를 통과해야 하고, 캐시가 아닌 것은 휴지통으로 보냅니다.
5. **재발 원인 차단**: 죽은 자동 실행 항목이나 고아 프로세스처럼 다시 쌓이게 만드는 원인을 찾습니다.

## 들어 있는 것

| 파일 | 역할 |
|---|---|
| `SKILL.md` | Claude가 따르는 순서와 판단 기준 |
| `references/locations.md` | 경로별 판단 기준표 |
| `scripts/survey.sh` | 읽기 전용 조사 |
| `scripts/check_targets.sh` | 삭제 직전 검사 (읽기 전용) |
| `scripts/to_trash.sh` | 검사를 통과한 것만 휴지통으로 이동 |

## 알아 둘 점

- 조사와 검사 스크립트는 아무것도 지우지 않습니다. 삭제는 Claude가 사용자 승인을 받은 뒤에만 합니다.
- 검사 통과는 "막을 이유를 못 찾음"이지 "안전함이 증명됨"이 아닙니다. 무엇이 사용자 데이터인지는 목록을 보고 직접 확인하세요.
- 휴지통으로 보낸 것은 휴지통을 비워야 공간이 확보됩니다.
- 음성 메모, iCloud 문서, 브라우저 프로필, 문서 폴더 등은 검사 스크립트가 삭제를 막습니다.

## 라이선스

MIT. 자유롭게 쓰고 고치고 다시 나눌 수 있으며, 사용으로 생긴 문제에 대해 작성자는 책임지지 않습니다.

---

## English

**mac-storage-cleanup** is a Claude skill for Macs that are low on disk space or show an unusually large "System Data" figure. It guides Claude to find what really takes up the disk and to remove only what is safe.

**macOS only.** It does not work on Windows or Linux. The scripts and the reference table assume macOS commands (`diskutil`, `launchctl`, `xcrun simctl`, …) and the macOS folder layout (`~/Library`, `/private/var/folders`). On any other system the scripts print "macOS only" and exit without doing anything.

### Tested environment

- macOS 27.0 and Xcode 27.2, on a single Mac.
- On other versions the survey script prints `!! WARNING` lines when a command does not answer as expected, but other versions have not been tried.
- The skill's instructions (`SKILL.md`) and reference table are written in Korean. The skill description includes English trigger phrases and tells Claude to answer in your language, but it has only been tested with requests in Korean. If Claude does not pick it up from an English request, name the skill in your request ("use the mac-storage-cleanup skill").

### Install

Option 1 — from GitHub:

```bash
git clone https://github.com/Neil-Jung/mac-storage-cleanup ~/.claude/skills/mac-storage-cleanup
```

Option 2 — if you received a `mac-storage-cleanup.skill` file (it is a zip archive):

```bash
unzip mac-storage-cleanup.skill -d ~/.claude/skills/
```

Then start a new Claude Code session and ask something like "my Mac is out of storage" or "System Data is huge, what is it?".

### What it does

1. **Survey (read-only)**: real volume usage, big folders, simulators, launch agents, long-running processes. A full survey takes 1–2 minutes.
2. **Filter out phantom sizes**: APFS clones and mount points show large sizes but use little or no real disk space.
3. **Classify**: regenerable caches, leftovers of removed apps, things in use right now, and user data.
4. **Delete only after approval**: Claude shows a list and deletes only what you approve. Every path must pass a check script right before deletion, and anything that is not a regenerable cache goes to the Trash instead.
5. **Stop the regrowth**: finds causes such as launch agents of removed apps and orphaned processes.

### What is inside

| File | Role |
|---|---|
| `SKILL.md` | The steps and judgment rules Claude follows (Korean) |
| `references/locations.md` | Per-path guidance table (Korean) |
| `scripts/survey.sh` | Read-only survey |
| `scripts/check_targets.sh` | Pre-delete check (read-only) |
| `scripts/to_trash.sh` | Moves paths to the Trash, only if they pass the check |

### Good to know

- The survey and check scripts delete nothing. Deletion happens only after you approve it.
- Passing the check means "no reason found to stop", not "proven safe". Look at the list yourself to confirm what is your data.
- Items moved to the Trash free no space until you empty the Trash.
- The check script refuses Voice Memos, iCloud documents, browser profiles, the Documents folder and similar user data.

### License

MIT. Use, modify and redistribute freely; the author accepts no liability for any problem arising from its use.
