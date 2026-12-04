# 경로별 판단 기준

조사에서 자주 나오는 큰 항목들. "분류"는 SKILL.md 3단계의 A(재생성 캐시) / B(삭제된 앱 잔여) / C(사용 중) / D(사용자 데이터)이고, 같은 경로라도 상황에 따라 달라지니 표의 분류는 출발점으로만 쓴다.

macOS 27.0 / Xcode 27.2에서 확인한 내용이다. OS 버전이 다르면 경로와 크기가 달라졌을 수 있으니 이 Mac에서 실제로 보이는 것을 우선한다. 여기 없는 항목은 SKILL.md 3단계의 "참고표에 없는 항목" 순서로 판단한다.

"지우는 법"에 `rm -rf`라고 적힌 것도 직전에 `scripts/check_targets.sh`를 통과시킨다. 분류 B는 `rm` 대신 `scripts/to_trash.sh`로 휴지통에 보낸다.

## 목차

- 허수 (실제 사용량 아님)
- 개발 도구 캐시
- Xcode · 시뮬레이터
- 브라우저
- 앱 데이터
- 임시 폴더
- 숨김 폴더
- 손대지 않는 것

## 허수 (실제 사용량 아님)

| 경로 | 설명 |
|---|---|
| `/private/var/folders/*/*/X/com.google.Chrome.code_sign_clone` | Chrome이 실행할 때마다 만드는 앱 클론. 정상 종료하면 지워지지만 강제 종료(자동화 도구가 헤드리스 Chrome을 kill)되면 남는다. APFS 클론이라 실제 점유는 표시의 약 1%. 사용 중인 것만 빼고 지워도 된다. Edge·Brave 등 Chromium 계열도 같은 이름 패턴의 폴더를 만든다 |
| `/private/var/run/com.apple.security.cryptexd` | 디스크 이미지 마운트 지점 |
| `/Library/Developer/CoreSimulator/Volumes/*` | 시뮬레이터 런타임 마운트 지점 |
| `~/Library/Developer/CoreDevice/DeviceFS` | 연결 기기·부팅된 시뮬레이터의 파일시스템 뷰 |

## 개발 도구 캐시

전부 A. 전용 명령이 있으면 그걸 쓴다.

| 경로 | 지우는 법 | 비고 |
|---|---|---|
| `~/.npm/_cacache` | `npm cache clean --force` | |
| `~/.npm/_npx` | `rm -rf` | npx로 띄운 프로세스(MCP 서버 등)가 쓰는 중인지 먼저 확인: `ps -axo command \| grep -E "[.]npm/_npx/[a-f0-9]{8}"` |
| `~/Library/Caches/pip` | `pip3 cache purge` | |
| `~/Library/Caches/Homebrew` | `brew cleanup -s --prune=all` | |
| `~/.cache/*` (huggingface, prisma, 각종 런타임) | `rm -rf` | 모델·바이너리 재다운로드 시간이 든다는 점을 알린다 |
| `~/Library/Caches/org.swift.swiftpm`, `node-gyp`, `typescript` | `rm -rf` | |
| `~/Library/Developer/Xcode/DerivedData` | `rm -rf` | 다음 빌드가 느려짐. 활발히 개발 중이면 작을 때는 굳이 안 지운다 |
| `~/.gradle/caches`, `~/.m2/repository`, `~/.pub-cache`, `~/.cargo/registry` | `rm -rf` | 해당 도구를 지금 쓰는지 확인. 쓰면 재다운로드 비용이 큼 |
| Docker (`~/Library/Containers/com.docker.docker`) | `docker system prune` | `rm`으로 지우지 않는다. 이미지·볼륨은 사용자 데이터일 수 있어 묻는다 |

## Xcode · 시뮬레이터

| 경로 | 분류 | 판단 |
|---|---|---|
| `/System/Library/AssetsV2/com_apple_MobileAsset_iOSSimulatorRuntime` | A~C | 런타임 하나에 약 8GB. `xcrun simctl runtime list -v`로 목록·마지막 사용 시각 확인. 지울 때는 `xcrun simctl runtime delete <UUID>` |
| 런타임 선택 기준 | | (1) 부팅된 기기가 있는 런타임은 남긴다 (2) 설치된 Xcode 버전과 짝인 런타임은 남긴다 — 없으면 Xcode가 플랫폼 재설치를 요구할 수 있다 (3) 딸린 기기가 전부 약 17MB(한 번도 부팅 안 함)인 추가 런타임, 특정 기기 전용 런타임은 삭제 후보 |
| `~/Library/Developer/Xcode/iOS DeviceSupport/*` | A | 기기 연결 때 iOS 버전별로 약 6.5GB씩 생김. 현재 기기 버전 외에는 삭제. 지워도 다음 연결 때 재생성 |
| `~/Library/Developer/CoreSimulator/Devices/*` | C/D | 기기별 앱·데이터. 약 17MB면 한 번도 안 켠 빈 기기, 그보다 크면 앱·데이터가 든 기기라 런타임과 따로 묻는다. 지울 때는 `xcrun simctl delete <UDID>`. `delete unavailable`은 런타임이 없어진 기기를 데이터째 지운다 |
| `/Library/Developer/CoreSimulator/Caches/dyld` | A | 시뮬레이터 부팅 중에는 건드리지 않는다 |
| `~/Library/Developer/Xcode/Archives` | D | 배포 아카이브. dSYM이 필요할 수 있어 묻는다 |

## 브라우저

| 경로 | 분류 | 판단 |
|---|---|---|
| `~/Library/Caches/Google/Chrome` | A | 브라우저 캐시 |
| `~/Library/Caches/Google/Chrome-headless` | A | 자동화가 쌓은 헤드리스 캐시 |
| `~/Library/Application Support/Google/Chrome` | D | 프로필(북마크·로그인·확장). 지우지 않는다 |
| 삭제된 브라우저의 프로필·캐시 | B | 앱이 없는 걸 확인하고 삭제 |

## 앱 데이터

| 경로 | 분류 | 판단 |
|---|---|---|
| Electron 앱의 `Cache`, `Code Cache`, `GPUCache`, `Service Worker` (Notion, Slack, Discord, VS Code 계열) | A | 앱을 닫은 상태에서 삭제. `Service Worker`는 폴더째 지워야 깔끔하다 |
| 에디터의 `globalStorage/state.vscdb`, `snapshots` (Cursor 등) | D | AI 채팅 기록 DB. 수십 GB가 되기도 한다. 사용자가 그 에디터를 더 안 쓴다고 할 때만 삭제 |
| `~/Library/Group Containers/group.com.apple.VoiceMemos.shared` | D | 녹음 파일 |
| `~/Library/Containers/com.kakao.KakaoTalkMac` 등 메신저 | D | 앱 설정의 저장 공간 관리에서 정리하도록 안내 |
| `~/Library/Parallels/Downloads`, UTM·VMware의 설치 이미지 | A | VM 생성 후에는 불필요한 ISO. VM 본체(`.pvm` 등)는 D |
| `~/Library/Application Support/Claude/vm_bundles` | C | 데스크톱 앱의 샌드박스 VM 이미지(약 11GB). 앱이 관리하고 필요 시 재생성. 앱 실행 중에는 지우지 않는다 |
| `/Library/Application Support/Logic`, `GarageBand`, `Final Cut Pro` | C | 사운드 라이브러리·공유 콘텐츠. 관리자 권한 필요. 앱의 사운드 라이브러리 관리에서 정리 |
| 앱이 없는 `~/Library/Application Support/<이름>` | B | `mdfind`로 앱 부재 확인. 수정 시각이 몇 달 전이면 더 확실 |

## 임시 폴더

| 경로 | 분류 | 판단 |
|---|---|---|
| `/private/tmp/*` | A/C | 재부팅하면 비워진다. 큰 것은 누가 쓰는지 확인 |
| `/private/tmp/claude-*/<프로젝트>/<세션 ID>` | C | 에이전트 세션의 작업 폴더. 조사 스크립트의 `sessions` 구역이 `RUNNING agent`(그 세션 ID로 에이전트가 떠 있음 → 사용 중)인지 알려 준다. 실행 중인 에이전트의 명령줄에는 `--resume=<세션 ID>`가 들어 있어서 폴더 이름과 짝이 맞는다. 프로세스가 없어도 폴더 자체가 아니라 **안쪽 파일**의 최근 수정 시각을 본다(`tasks/`, `scratchpad/` 안이 계속 바뀐다). 몇 시간 안에 바뀌었으면 사용 중. `lsof`에 안 잡혀도 사용 중일 수 있다 |
| `$(getconf DARWIN_USER_TEMP_DIR)` 아래 `pytest-of-*`, `flutter_tools.*` | A | 테스트·빌드 임시 |
| 같은 곳의 프로젝트별 임시 폴더 | C | 어느 작업의 것인지 모르면 남긴다 |

## 숨김 폴더

| 경로 | 분류 | 판단 |
|---|---|---|
| `~/.<도구>/logs/*.log`가 GB 단위 | A + 원인 | 로그는 지워도 되지만 왜 커졌는지 본다 — 대개 죽은 자동 실행 항목의 재시작 루프 (SKILL.md 6단계) |
| `~/.claude/projects` | D | 세션 기록. 지우면 이전 대화 재개 불가 |
| `~/.rustup`, `~/.cargo`, `~/.vscode`, `~/.codex` 등 | C | 툴체인·확장. 쓰는지 확인 안 되면 남긴다. 비대화형 셸의 `PATH`는 사용자의 것과 달라서 `which`가 "not found"여도 안 쓴다는 증거가 못 된다 |
| 삭제된 도구의 `~/.<이름>` | B | 사용자가 만든 설정·스킬·플랜이 섞여 있을 수 있으니 큰 것(기록·캐시)만 먼저 지우고 나머지는 묻는다 |

## 손대지 않는 것

- `~/Library/Caches/CloudKit`, `~/Library/Mobile Documents` — iCloud 동기화가 사용 중
- `/private/var/vm` — 스왑·잠자기 이미지
- `/private/var/db`, `/System` 아래 전부(시뮬레이터 런타임 제외), Preboot·Recovery 볼륨
- `SiriTTS`, `GeoServices`, `com.apple.*` 캐시 — 작고 시스템이 관리
- 로컬 Time Machine 스냅샷 — 클 때만 `tmutil thinlocalsnapshots / 999999999999 4`를 사용자에게 제안
