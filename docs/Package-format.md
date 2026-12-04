# GUI 패키지 형식 (v0.2 초안)

GUI Builder가 만들고 GUI Player가 실행하는 파일 형식입니다. 화면 크기, 페이지, 위젯, 장치 연결, 위젯 동작(GuiScript)을 모두 담습니다.

- 위젯은 **칸(셀) 그리드 위의 블록**입니다. LEGO처럼 1×1, 2×1, 1×3, 2×2 … 크기의 블록을 원하는 칸에 빈틈 없이 놓습니다(5.2). 픽셀 좌표는 저장하지 않습니다.
- 모양은 **테마**(패키지 전체)와 위젯별 스타일로 정합니다(5.6). 같은 블록 구성으로 고객마다 다른 디자인을 만듭니다.

- 패키지에는 실행 코드가 없습니다. 레이아웃은 JSON이고 동작은 GuiScript 텍스트입니다([GuiScript 명세](GuiScript-spec.md)).
- Builder의 미리보기와 Player는 같은 렌더러(`shared/`)로 이 형식을 그립니다. 그래서 Builder에서 보이는 화면이 Player 화면과 같습니다.
- Player는 불러올 때 JSON 구조와 모든 스크립트를 다시 검증합니다. 오류가 있는 위젯의 스크립트는 실행하지 않습니다.

## 1. 파일 구성

확장자는 `.guipkg`이고 내용은 zip입니다.

```
my_mixer.guipkg
├── package.json        # 이 문서에서 정의하는 내용 전부
└── assets/
    ├── images/knob.png
    └── fonts/NanumGothic.ttf
```

- 에셋은 `package.json` 안에서 `assets/...` 상대 경로로 가리킵니다.
- 패키지 밖의 경로(절대 경로, `..`)는 허용하지 않습니다.

## 2. 최상위 구조

```json
{
  "format": "guipkg",
  "formatVersion": 2,
  "meta":    { "name": "Studio A Mixer", "author": "Jimmy", "created": "2026-10-04T10:00:00Z" },
  "theme":   { ... },
  "styles":  { ... },
  "devices": { ... },
  "layouts": [ ... ],
  "assets":  [ ... ]
}
```

| 키 | 설명 |
|---|---|
| `format` | 항상 `"guipkg"` |
| `formatVersion` | 정수. 현재 `2`. Player가 아는 버전보다 크면 열지 않고 "Player를 업데이트하세요"라고 안내합니다. `1`(픽셀 좌표)은 불러올 때 칸으로 바꿉니다(5.8). |
| `meta` | 이름, 만든 사람, 만든 시각. 동작에는 영향이 없습니다. |
| `theme` | 패키지 전체의 모양 (5.6). 비어 있으면 기본 테마입니다. |
| `styles` | 이름 붙인 스타일 (5.6). 위젯의 `class`로 가리킵니다. |
| `devices` | 장치 연결 (4장). 모든 레이아웃이 공유합니다. |
| `layouts` | 화면 종류별 레이아웃 (3장). 각각 `screen`, `grid`, `pages`(5장)를 가집니다. |
| `assets` | (선택) 나중에 아무 페이지에나 넣을 블록 목록 (5.10). Player는 쓰지 않습니다. |

## 3. 레이아웃과 화면

### 3.1 레이아웃 여러 개 (태블릿, 스마트폰, 폴더블)

화면 크기와 모양이 크게 다른 기기를 한 패키지로 지원합니다. 특히 폴더블은 **실행 중에 화면 모양이 바뀝니다**. 접으면 길쭉하고(약 21:9), 펴면 거의 정사각형(약 6:5)입니다. 레이아웃 하나로는 두 화면에 모두 맞출 수 없으므로, 화면마다 레이아웃을 따로 둡니다.

```json
"layouts": [
  { "id": "layout1", "name": "Tablet",        "screen": { "width": 1280, "height": 800, ... }, "grid": { "cols": 12, "rows": 8 }, "pages": [ ... ] },
  { "id": "layout2", "name": "Phone",         "screen": { "width": 393,  "height": 852, ... }, "grid": { "cols": 4,  "rows": 8 }, "pages": [ ... ] },
  { "id": "layout3", "name": "Fold unfolded", "screen": { "width": 690,  "height": 829, ... }, "grid": { "cols": 6,  "rows": 7 }, "pages": [ ... ] }
]
```

| 규칙 | 설명 |
|---|---|
| 같은 ID = 같은 컨트롤 | 레이아웃이 달라도 위젯 ID가 같으면 같은 컨트롤입니다. 값, 수신 규칙, 스크립트가 이어집니다. |
| 연결 복사 (여러 페이지) | 한 레이아웃 안에서도 같은 ID의 위젯을 여러 페이지에 둘 수 있습니다(Builder: Ctrl+C → 다른 페이지에서 Ctrl+Shift+V). 값, 스크립트, 수신 규칙, 모양을 모두 공유하고 `col`, `row`, `cw`, `ch`만 페이지마다 따로입니다. Builder는 한 곳을 고치면 나머지에 그대로 복사하고, ID를 바꾸면 모든 복사본의 ID를 같이 바꿉니다. 한 페이지에 같은 ID가 두 번 있을 수는 없습니다. Ctrl+V는 Duplicate처럼 새 ID로 붙입니다. |
| 새 레이아웃 | Builder의 "+ Layout"은 현재 레이아웃을 새 화면 크기로 복사합니다. 블록은 같은 칸에 있고 칸 크기만 화면에 맞게 바뀝니다. 그다음 칸 개수와 배치를 다듬습니다(폰에서는 칸 수를 줄이고 블록을 다시 쌓거나 페이지를 나누는 식). 블록을 새 칸 수에 맞게 자동으로 다시 쌓는 기능(reflow)은 예정입니다. |
| 페이지 | 페이지 ID는 모든 레이아웃에 똑같이 있어야 합니다. `page "scene2"`가 어느 레이아웃에서든 동작해야 하기 때문입니다. Builder의 "+ Page"는 모든 레이아웃에 페이지를 추가합니다. |
| 레이아웃 선택 | Player는 **현재 화면 비율에 가장 가까운** 레이아웃을 고릅니다(비율의 로그 차이로 비교). 창 크기가 바뀌면(폴더블 접기/펴기, 회전) 다시 고릅니다. 바뀔 때 현재 페이지와 위젯 값은 유지됩니다. |
| 화면 방향 | 레이아웃이 모두 같은 방향이면 Player는 그 방향으로 화면을 고정합니다. 가로와 세로 레이아웃이 모두 있으면 기기 회전을 따라갑니다. |

**Builder 해상도 프리셋** (논리 단위 dp/pt. Mac은 기본 "보기 해상도", 폴더블은 Galaxy Z Fold/Flip급 기준 근사치)

새 패키지의 기본 목표 해상도는 **FHD 1920×1080 (가로)** 입니다.

| 종류 | 크기 |
|---|---|
| PC | **FHD 1920×1080 (기본)**, QHD 2560×1440, 4K UHD 3840×2160, WUXGA 1920×1200 |
| Mac | MacBook Air 13 1470×956, Air 15 1710×1112, Pro 14 1512×982, Pro 16 1728×1117, iMac 24 2240×1260 |
| 태블릿 | 1280×800, 1920×1200, iPad 1024×768, 2048×1536 |
| 스마트폰 | 360×800, 412×915, iPhone 393×852, iPhone Max 430×932 |
| 폴더블 | 접힘(커버) 344×882, 펼침(안쪽) 690×829, 플립 펼침 411×1006 |

**나중에 다룰 것**: 노치, 둥근 모서리, 폴더블 접힘선(hinge)을 피하는 안전 영역 처리. 작은 화면에서 너무 작은 위젯 경고(손가락 크기 기준). 한 레이아웃에서 복제나 그룹을 바꿨을 때 다른 레이아웃에 반영하는 도구.

### 3.2 화면: 기준 해상도 + 맞춤 규칙

각 레이아웃의 `screen`입니다.

```json
"screen": {
  "width": 1280,
  "height": 800,
  "orientation": "landscape",
  "fit": "keep",
  "background": "#1E1E1E"
}
```

| 키 | 값 | 설명 |
|---|---|---|
| `width`, `height` | 정수 (320~7680) | **기준 해상도** (논리 픽셀). 칸 크기는 이 크기와 `grid`에서 계산합니다(5.2). |
| `orientation` | `landscape` \| `portrait` | 이 레이아웃의 화면 방향 (3.1의 화면 방향 규칙) |
| `fit` | `keep` \| `expand` | 실제 기기 비율이 다를 때의 처리 (아래) |
| `background` | 색 | 여백과 페이지 배경 기본색 |

**`fit` 규칙**
- `keep` (기본): 비율을 유지한 채 화면에 꽉 차게 확대/축소합니다. 남는 영역은 `background` 색으로 채웁니다. 위젯 배치가 절대 바뀌지 않습니다.
- `expand`: 확대/축소는 같지만 남는 영역까지 페이지로 씁니다. 위젯의 `anchor`(5.2)에 따라 가장자리 위젯이 늘어난 영역 쪽으로 붙습니다. 비율이 크게 다른 기기도 지원해야 할 때 씁니다.

Godot에서는 `stretch_mode = canvas_items`, `stretch_aspect = keep` / `expand`에 해당합니다.

**Builder에서 기준 해상도를 바꾸면** 블록은 같은 칸에 그대로 있고 칸 크기만 다시 계산됩니다. 그래서 배치가 깨지지 않습니다. 글자 크기는 가로·세로 비율 중 작은 쪽으로 조정합니다. 이 작업은 실행 취소할 수 있습니다.

**기기 미리보기**: Builder는 자주 쓰는 기기 비율로 `fit` 결과를 미리 보여줍니다(예정).

## 4. 장치

GuiScript에서 쓰는 장치 이름(`mixer1`, `light1` …)을 여기서 정의합니다. 위젯은 이름만 쓰므로, 현장에서 IP가 바뀌어도 여기 한 곳만 고치면 됩니다.

```json
"devices": {
  "mixer1": { "protocol": "tcp",    "host": "192.168.0.10", "port": 5000 },
  "light1": { "protocol": "artnet", "host": "192.168.0.50", "universe": 0 },
  "synth":  { "protocol": "midi",   "port": "IAC Bus 1" },
  "relay":  { "protocol": "gpio",   "chip": "gpiochip0" }
}
```

- 장치 이름 규칙: 영문으로 시작, 영문/숫자/`_`, 최대 32자.
- `protocol` 값은 GuiScript의 `Protocols`와 같습니다: `tcp`, `udp`, `serial`, `artnet`, `sacn`, `dmx-usb`, `midi`, `gpio`, `ir`.
- 프로토콜별 설정 키(`host`, `port`, `baud` …)는 장치 드라이버를 구현할 때 확정합니다.
- 현장마다 달라지는 값(IP 등)은 Player 설정 화면에서 바꿀 수 있게 할 예정입니다(미정).

### 4.1 장치 프로필 (예정)

표준 위젯(5.3)이 장치를 알아서 제어하게 하는 데이터입니다. 개발자가 만들어 Player에 넣습니다. 사용자는 GDScript도 GuiScript도 쓰지 않고 장치만 고릅니다.

```json
"devices": {
  "proj_left": { "protocol": "tcp", "host": "192.168.0.21", "port": 4352, "profile": "pjlink" }
}
```

- 프로필은 기능 이름(예: 프로젝터의 `power.on`, `shutter.close`, `input.select`)마다 보낼 명령과, 받은 메시지를 상태로 바꾸는 규칙을 담습니다. 예: PJLink, 제조사별 RS-232 명령표.
- 프로젝터 위젯을 `proj_left`에 연결하면 전원/셔터/입력 버튼의 명령과 상태 표시가 프로필에서 채워집니다.
- 프로필이 없는 장치는 지금처럼 위젯의 `on`(GuiScript)과 `receive` 규칙을 직접 적습니다.
- 프로필도 실행 코드가 아니라 데이터입니다. iOS에서 내려받은 실행 코드를 쓸 수 없다는 제약을 지킵니다.
- 프로필 형식과 기본 제공 목록은 표준 위젯을 만들 때 확정합니다.

## 5. 페이지와 위젯

각 레이아웃의 `pages`입니다.

```json
"pages": [
  {
    "id": "main",
    "name": "메인",
    "widgets": [ ... ]
  }
]
```

- 페이지 `name`(에디터에 보이는 이름)과 `id` 모두 GuiScript의 `page "INPUT"`, `page "main"`에서 쓸 수 있습니다. 이름이 다른 페이지의 `id`와 같으면 이름이 먼저입니다. 페이지 이름을 바꾸면 스크립트의 이름도 직접 고쳐야 합니다.
- `background`(선택): 이 페이지만의 배경색. 없으면 테마의 `background`를 씁니다.
- `widgets` 배열 순서가 그리기 순서입니다. 블록은 겹치지 않으므로 순서는 거의 상관없습니다.

### 5.1 위젯 공통 속성

```json
{
  "id": "ch1_fader",
  "type": "fader",
  "col": 2, "row": 0, "cw": 1, "ch": 3,
  "anchor": "top-left",
  "visible": true,
  "enabled": true,
  "class": "danger",
  "style": { ... },
  "value": { "min": 0, "max": 1, "step": 0, "default": 0 },
  "motion": { ... },
  "on": { "change": "send mixer1 \"SET CH1 VOL $value\\n\"" },
  "receive": [ ... ]
}
```

| 키 | 설명 |
|---|---|
| `id` | **패키지 전체에서 고유**. 수신 규칙과 스크립트가 위젯을 가리킬 때 씁니다. 장치 이름과 같은 규칙. 예외: 같은 위젯을 여러 페이지에 둘 때(연결 복사)는 같은 ID가 여러 페이지에 있을 수 있지만, **한 페이지에는 한 번만** 있습니다. |
| `type` | 위젯 종류 (5.3) |
| `col, row` | 블록의 왼쪽 위 칸 (0부터). 바깥 그리드(페이지, 패널, 그룹) 기준입니다. |
| `cw, ch` | 블록 크기 (칸 수, 1 이상) |
| `anchor` | `fit: expand`일 때 붙을 가장자리. `top-left`(기본), `top-right`, `bottom-left`, `bottom-right`, `center` 등 |
| `class` | (선택) `styles`에 정의한 스타일 이름 (5.6) |
| `style` | 이 위젯만의 색, 글꼴, 이미지 등 (5.6) |
| `value` | 위젯 값 (5.4) |
| `motion` | 페이더/엔코더를 움직일 때의 동작 (5.5) |
| `on` | 이벤트별 GuiScript (6장) |
| `receive` | 장치에서 받은 메시지로 값을 바꾸는 규칙 (7장) |

### 5.2 칸 그리드 (LEGO 블록)

화면을 칸으로 나누고, 위젯은 칸 단위 크기를 가진 블록으로 놓습니다. 테트리스는 비유일 뿐이고 블록이 저절로 떨어지지는 않습니다. 사용자가 원하는 칸에 놓되, **블록끼리 겹치거나 그리드 밖으로 나갈 수 없습니다**.

**레이아웃 그리드**

```json
"grid": { "cols": 12, "rows": 8, "gap": 8, "padding": 16 }
```

| 키 | 설명 |
|---|---|
| `cols`, `rows` | 칸 개수. 새 레이아웃은 열 24개에 링크(`square`)가 켜진 상태로 시작하고, 행은 칸이 정사각형에 가장 가깝게 정해집니다. 예: 1280×800 → 24×15, 800×1280 → 24×39. (`grid`가 없는 파일을 불러오면 칸 하나가 약 120 논리 픽셀이 되게 정합니다, 최소 4×4.) |
| `gap` | (선택) 칸 사이 간격(픽셀). 없으면 테마의 `gap` |
| `padding` | (선택) 화면 가장자리와 그리드 사이 여백(픽셀). 없으면 테마의 `padding` |
| `square` | (선택) `true`면 칸을 정확한 정사각형(1:1)으로 만듭니다. 칸 한 변은 가로·세로로 계산한 칸 크기 중 작은 쪽이고, 그리드는 가운데 정렬되어 **왼쪽과 오른쪽 여백이 같고, 위쪽과 아래쪽 여백도 같습니다**. `padding`은 가장 작은 여백이고, 남는 공간은 그 축의 양쪽에 반씩 나뉩니다. Builder에서는 Columns/Rows 옆의 링크(체인) 버튼이며, 켜져 있으면 열을 바꿀 때 행이(행을 바꾸면 열이) 정사각형에 가장 가깝게 자동으로 따라 바뀝니다. 16:9 화면에서는 열 1개당 행이 약 0.56개라서, 열을 늘려도 행이 그대로일 때가 있습니다. |

칸 크기는 계산합니다: `칸 너비 = (화면 너비 − 2 × padding − (cols − 1) × gap) / cols`. 블록의 픽셀 사각형은 `x = padding + col × (칸 너비 + gap)`, `너비 = cw × 칸 너비 + (cw − 1) × gap`입니다(높이도 같음). 그래서 해상도, 칸 수, 간격, 테마 중 무엇을 바꿔도 모든 블록이 일관되게 다시 배치됩니다.

**블록 안의 그리드 (중첩)**

패널과 그룹은 안에 자기 그리드를 가집니다. 안쪽 블록의 `col, row, cw, ch`는 그 그리드 기준입니다.

```json
"grid": { "cols": 2, "rows": 12, "gap": 4 }
```

- `grid`가 없으면 **차지한 칸 수와 같은 그리드**(`cw × ch`)에 바깥과 같은 `gap`을 씁니다. 그러면 안쪽 칸이 바깥 칸과 줄이 맞아서, 블록을 그룹으로 묶어도 화면이 그대로입니다.
- 칸을 더 잘게 나누면(예: 1칸 너비 그룹에 `cols: 2`) 얇은 레벨 미터처럼 한 칸보다 작은 요소도 놓을 수 있습니다.
- 패널은 제목 띠와 안쪽 여백(테마 `panel.titleHeight`, `panel.padding`)을 뺀 영역을 그리드로 나눕니다.

**크기 규칙**

| 놓는 곳 | 블록 크기 |
|---|---|
| 페이지, 패널 | 위젯 종류가 정한 크기 중 하나 (5.3의 "크기"). 예: 페이더 1×2 ~ 1×5, 2×1 ~ 4×1 |
| 그룹 (컴포넌트 안쪽) | 아무 크기 (1×1 이상) |

**Builder 동작**
- 끌어 놓을 때 들어갈 칸을 초록 고스트로 보여 줍니다. 놓은 자리에 공간이 없으면 가장 가까운 빈칸에 놓고, 빈칸이 전혀 없으면 놓을 수 없습니다.
- 옮기기와 크기 바꾸기는 칸 단위입니다. 겹치거나 밖으로 나가면 빨간 테두리로 표시하고, 손을 떼면 원래 자리로 돌아갑니다.
- 손으로 고친 파일이나 이전 형식에서 바꾼 파일에 겹친 블록이 있으면 빨간 테두리로 계속 표시합니다. Player는 그대로 그립니다.
- **화면 밖 경고**: 어떤 방법으로도 전체가 보일 수 없는 위젯(화면 가장자리를 넘었거나, 스크롤 영역이 움직일 수 있는 범위 밖)은 계층 창에서 **빨간색**(`off screen`)으로 표시합니다. 접힌 상위 줄에도 빨간색으로 안쪽 개수를 보여 줍니다. 캔버스에는 개수와 해결 방법을 알리는 빨간 배너를 띄우고, 위젯이 벗어난 쪽 화면 가장자리에 빨간 띠를 그립니다. 배너를 클릭하면 화면 밖 블록(같은 그리드에 있는 것)이 모두 선택되고, Delete로 지울 수 있습니다. 스크롤하면 보이는 위젯과 다른 페이지의 위젯은 정상입니다. 현재 보고 있는 페이지를 검사합니다.
- 회전은 지원하지 않습니다.

### 5.3 위젯 종류

위젯 종류는 개발자가 **위젯 레지스트리**(`shared/gui_core/gui_widget_types.gd`) 한 곳에 정의합니다. 항목마다 팔레트 분류, 기본 크기, 허용 크기, 이벤트, 인스펙터에 보일 속성, 새 위젯의 기본값을 적습니다. 새 위젯 종류를 추가하면 Builder의 팔레트와 인스펙터가 자동으로 따라옵니다.

**기본 요소 (현재)**

| `type` | 분류 | 기본 크기 | 크기 (페이지·패널) | 값 | 이벤트 | 설명 |
|---|---|---|---|---|---|---|
| `button` | Basic | 1×1 | 1×1 ~ 4×4 (가로·세로 1칸 단위) | 0/1 | `press`, `release`, `change` | `mode`: `momentary`(누르는 동안 1) \| `toggle`(누를 때마다 0↔1). 팔레트에는 Button 하나만 있습니다(1×1로 놓이고, 캔버스나 인스펙터에서 4×4까지 늘립니다). `style.icon`: `none` \| `up` \| `down` \| `left` \| `right` (화살표) \| `stop` (정지 ■) \| `pause` (일시정지 ❚❚) \| `record` (녹화 ●, 기본 빨간색) \| `rewind` (되감기 ◀◀) \| `ffwd` (빨리 감기 ▶▶) \| `prev` (이전 트랙 ⏮) \| `next` (다음 트랙 ⏭). `style.iconColor`로 아이콘 색을 바꿀 수 있습니다(기본: 글자색, record는 테마 `danger`). 팔레트의 Arrow ↑↓←→, Stop ■, Pause ❚❚, Record ●, Rewind ◀◀, Fast fwd ▶▶, Prev track ⏮, Next track ⏭는 아이콘만 있는 1×1 버튼이며 ID는 `arrow_up1`, `stop1`, `pause1`, `record1`, `rewind1`, `ffwd1`, `prev1`, `next1` 식입니다. 아이콘과 `text`가 둘 다 있으면 아이콘이 위, 글자가 아래에 놓입니다. |
| `fader` | Basic | 1×3 | 1×2 ~ 1×5, 2×8, 2×1 ~ 4×1, 8×2 | min~max | `change`, `touch`, `release` | 직선 슬라이더. 긴 쪽 방향으로 움직입니다(세로 블록이면 세로 페이더). 아래 "페이더 모양" |
| `fader_meter` | Basic | 2×8 | 2×4 ~ 2×8 | `fader`, `meter` 각각 min~max | `fader`만 `change`, `touch`, `release` | 페이더 + VU 미터(팔레트 이름 "Fader + VU"). 왼쪽 2/3는 세로 페이더, 오른쪽 1/3은 VU 미터입니다. 블록 어디를 만져도 페이더가 움직이고, 미터는 수신한 값만 표시합니다(`meter`에는 `on`이 없음). 이벤트는 `ch1.fader` 식으로 나갑니다. 페이더 모양은 `fader`와 같습니다(아래 "페이더 모양"). 미터 스타일: `style.meterTop`, `style.meterBottom`(미터 위·아래 여백 px, 기본 0), `style.meterWidth`(미터 폭 px, 0 = 오른쪽 1/3 자동), `style.meterRight`(오른쪽 여백 px, 기본 0), `style.segmentGap`(칸 사이 간격 px, 기본 2), `style.meterBackground`(미터 칸 뒤 띠 색, 새 위젯은 `#101113`, 값이 없으면 배경색을 50 % 어둡게). `style.background`는 페이더와 미터를 포함한 블록 전체를 칠합니다, `style.segments`(기본 16), `style.yellowCount`, `style.redCount`, `style.lowColor`(테마 `ok`), `style.warnColor`, `style.peakColor`. 아래 "여러 값을 가진 위젯" |
| `encoder` | Basic | 1×1 | 1×1, 2×2, 3×3 | min~max | `change`, `touch`, `release` | 1단 엔코더(팔레트 이름 "Encoder 1-layer"). 로터리 엔코더/노브. 끝이 있는 노브와 무한 회전 모두 (5.5) |
| `dual_encoder` | Basic | 2×2 | 1×1, 2×2, 3×3 | `outer`, `inner` 각각 min~max | 부분마다 `change`, `touch`, `release` | 2단 엔코더(팔레트 이름 "Encoder 2-layer"). 바깥 링과 안쪽 노브가 한 축에 있습니다(예: 바깥 = 주파수, 안쪽 = 게인). 아래 "여러 값을 가진 위젯" |
| `label` | Display | 2×1 | 아무 크기 | 텍스트 | — | 글자 표시. 수신으로 글자를 바꿀 수 있습니다. `style.align`: `center`(기본) \| `left` \| `right`. 왼쪽/오른쪽 정렬은 블록 가장자리에서 8px 안쪽에 맞춥니다. |
| `led` | Display | 1×1 | 아무 크기 | 0~1 | — | 상태 표시등. 값에 따라 밝기/색이 바뀝니다. |
| `meter` | Display | 1×4 | 아무 크기 | min~max | — | VU 미터(팔레트 이름 "VU Meter"). LED 칸이 아래부터 값만큼 켜집니다(가로가 더 긴 블록이면 왼쪽부터). `style.segments`: 칸 수(기본 12). `style.yellowCount`, `style.redCount`: 맨 위 빨간 칸 수(기본 1)와 그 아래 노란 칸 수(기본 3). 나머지는 초록입니다. 색은 `style.color`(낮음, 테마 `ok`), `style.warnColor`(중간, 테마 `warning`), `style.peakColor`(높음, 테마 `danger`). 수신으로 값을 받아 표시합니다. |
| `image` | Display | 2×2 | 아무 크기 | — | `press` | 그림. 누르면 이벤트를 낼 수 있습니다. `style.image`(경로), `style.fit`: `contain`(기본, 비율 유지하며 전부 보임) \| `cover`(비율 유지하며 꽉 채움, 넘치는 부분 잘림) \| `stretch`(늘려서 채움) |
| `background` | Display | 4×3 | 아무 크기 | — | — | 배경 그림. **겹침 규칙에서 빠져서** 다른 블록 밑에 깔 수 있고, 같은 페이지·패널의 다른 블록보다 항상 뒤에 그려집니다. `area`: `full`(기본, 페이지면 화면 전체, 패널이면 제목 띠 아래 전체) \| `cells`(자기 칸만). `style.image`, `style.fit`(기본 `cover`), `style.opacity`(0~100 %), `style.background`(그림 밑에 깔 단색, 선택). Builder 캔버스에서 클릭으로는 선택되지 않으며(앞의 위젯을 가리지 않도록) 계층 패널에서 선택합니다. |
| `panel` | Structure | 4×3 | 아무 크기 | — | — | 제목 띠가 있는 상자. 안에 자기 그리드로 위젯을 담습니다(`title`, `children`, `grid`). |
| `scroll` | Structure | 8×5 | 아무 크기 | — | — | 스크롤 영역. 화면에 보이는 것보다 많은 열을 담고 좌우로 움직입니다(`children`, `grid`). 아래 "스크롤 영역" |
| `group` | Structure | — | 아무 크기 | — | — | 컴포넌트. 위젯을 묶어 복제해서 씁니다 (5.7). 팔레트에는 없고 Group 명령으로 만듭니다. |
| `repeat` | Structure | — | 복사본에서 정해짐 | — | — | 반복 영역. 블록 하나를 번호를 붙여 여러 번 보여 줍니다(장치 64대 × 존 16개 등). 팔레트에는 없고 Repeat 명령으로 만듭니다. 아래 "반복 영역" |

모든 위젯은 **값 하나**를 가집니다(`label`은 텍스트, `image`/`panel`/`group`은 없음). 보낼 때는 이 값이 GuiScript의 `$value`가 되고, 받을 때는 이 값이 바뀝니다. 예외는 아래의 "여러 값을 가진 위젯"이고, 이때도 **부분 하나에 값 하나**입니다.

**페이더 모양** (`fader`, `fader_meter`)

| 키 | 설명 | 기본값 |
|---|---|---|
| `style.background` | 페이더 배경 색. 새 페이더는 `#202226`, 값이 없으면 테마 `surface`를 30 % 어둡게 | `#202226` |
| `style.capImage` | 페이더 캡(손잡이) 그림 경로. 캡 크기에 맞춰 늘려 그립니다. 없으면 밝은 사각형 | 없음 |
| `style.capWidth`, `style.capHeight` | 캡 크기(px). 0이면 움직이는 방향과 수직인 쪽은 페이더 폭에서 4px을 뺀 길이, 움직이는 방향 쪽은 그림 비율대로(그림이 없으면 페이더 길이의 8 %, 12~40px) | 0 |
| `style.trackColor` | 가이드 선(캡이 움직이는 선) 색 | 테마 `border` |
| `style.trackWidth` | 가이드 선 두께(px). 0이면 선과 채움을 모두 그리지 않음 | 4 |
| `style.trackTop`, `style.trackBottom` | 가이드 선의 위·아래 끝이 블록 끝에서 떨어진 거리(px). 가로 페이더면 오른쪽·왼쪽 | 8 |
| `style.travelTop`, `style.travelBottom` | 캡이 움직일 수 있는 범위. 최대값일 때 캡 위 끝이 블록 위에서, 최소값일 때 캡 아래 끝이 블록 아래에서 이만큼 떨어집니다(px). 가로 페이더면 오른쪽·왼쪽. 터치도 이 범위를 기준으로 계산합니다 | 0 |
| `style.color` | 가이드 선 중 캡 중심 아래(가로면 왼쪽) 채움 색 | 테마 `primary` |

**여러 값을 가진 위젯 (부분)**

2중 엔코더처럼 한 위젯에 조작부가 둘 이상이면, 부분(part)마다 값, 움직임, 스크립트, 수신 규칙을 따로 가집니다. 부분 이름은 레지스트리의 `parts`에 정합니다.

```json
{
  "id": "eq1", "type": "dual_encoder",
  "col": 0, "row": 0, "cw": 2, "ch": 2,
  "motion": { "drag": "vertical", "sensitivity": 1.0, "acceleration": true, "resetOnDoubleTap": true, "sendInterval": 20 },
  "style": { "color": "#3A7BD5", "innerColor": "#F5A623" },
  "outer": {
    "label": "Freq",
    "value": { "min": 20, "max": 20000, "step": 1, "default": 1000 },
    "motion": { "endless": false, "angleRange": 270 },
    "on": { "change": "send mixer1 \"EQ1 FREQ $value\\n\"" },
    "receive": [ { "device": "mixer1", "text": "EQ1 FREQ {n}" } ]
  },
  "inner": {
    "label": "Gain",
    "value": { "min": -15, "max": 15, "step": 0.5, "default": 0 },
    "motion": { "endless": false, "angleRange": 270 },
    "on": { "change": "send mixer1 \"EQ1 GAIN $value\\n\"" },
    "receive": [ { "device": "mixer1", "text": "EQ1 GAIN {n}" } ]
  }
}
```

| 키 | 설명 |
|---|---|
| `outer`, `inner` | 부분. 각각 `label`(이름), `value`, `motion`, `on`, `receive`를 가집니다. 스크립트의 `$value`는 그 부분의 값입니다. |
| `motion` (위젯) | 두 부분이 같이 쓰는 움직임(끌기 방향, 감도 등). 부분의 `motion`이 같은 키를 덮어씁니다(`endless`, `angleRange` 등). |
| `style.color`, `style.innerColor` | 바깥 링과 안쪽 노브 색. 기본값은 테마의 `primary`, `secondary` |

- **터치**: 안쪽 노브(반지름의 약 58%) 안을 누르면 안쪽, 그 바깥 링을 누르면 바깥 값이 바뀝니다. 그다음 끄는 동안에는 처음 고른 부분만 움직입니다. 두 번 탭하면 누른 부분만 기본값으로 돌아갑니다.
- **이벤트 이름**: 부분의 이벤트는 `위젯ID.부분`으로 구분합니다(`eq1.outer`, `eq1.inner`). 위젯 ID에는 `.`을 쓸 수 없으므로 헷갈리지 않습니다.
- 1×1 크기는 손가락으로 안쪽과 바깥을 구분하기 어려우므로 2×2 이상을 권장합니다.

**스크롤 영역** (`scroll`)

한 페이지에서 32채널처럼 화면보다 넓은 구성을 다룹니다. 안쪽 칸은 바깥 칸과 크기가 같고, `cw`는 보이는 열 수, `grid.cols`는 전체 열 수(최대 1024)입니다. 화살표가 있으면 블록의 한 줄을 바(`◀`, 뱅크 버튼, 스크롤바, `▶`)로 쓰고 나머지 줄(`ch − 1`)이 안쪽 행이 됩니다. 예: 32열 화면에 `cw: 32, ch: 16`, `grid.cols: 64`면 2칸 폭 채널 32개 중 16개가 보입니다.

```json
{ "id": "scroll1", "type": "scroll", "col": 0, "row": 2, "cw": 32, "ch": 16,
  "bar": "top", "step": 0, "bankButtons": true, "bank": 0, "bankLabel": "range", "bankNames": "",
  "grid": { "cols": 64 }, "children": [ ... ] }
```

| 키 | 설명 | 기본값 |
|---|---|---|
| `bar` | 바의 위치: `top`, `bottom`, `none`(바 없이 스와이프와 휠만) | `top` |
| `barStyle` | 바 모양: `track` = 화살표·뱅크 버튼·스크롤바 \| `pages` = 가운데에 `< 1 2 3 >`만 (현재 뱅크 번호는 굵게, 나머지는 흐리게, 트랙 없음). `pages`는 `bankButtons`와 상관없이 번호를 보이고, 번호가 바에 다 들어가지 않으면 현재 번호만 보입니다 (`< 7 >`). 화살표와 번호 색은 `style.color`(없으면 글자색) | `track` |
| `step` | 화살표 한 번에 움직이는 열 수. 0이면 보이는 폭의 절반(16채널 화면이면 8채널) | 0 |
| `bankButtons` | 뱅크 버튼 표시 | `true` |
| `bank` | 뱅크 하나의 열 수. 0이면 보이는 폭 | 0 |
| `bankLabel` | 뱅크 버튼 이름 방식: `range` = 그 뱅크 안 블록의 첫 번째 `params` 값 범위(`1–16`, `17–32`) \| `number` = 번호(`1`, `2`, `3` …) | `"range"` |
| `bankNames` | 뱅크 이름, 쉼표로 구분. `bankLabel`보다 우선합니다. 없으면 `bankLabel`대로, 범위를 만들 수 없으면 번호 | `""` |
| `style.color`, `style.background` | 화살표·뱅크·스크롤바 강조색, 영역 배경색 | `primary`, 없음 |

- **조작**: ◀ ▶, 뱅크 버튼, 스크롤바 끌기, 빈 곳이나 `label`/`led`/`meter` 위에서 좌우 스와이프, 좌우 휠 또는 Shift+휠. **버튼·페이더·엔코더 위에서는 스와이프가 동작하지 않아** 화면을 넘기다가 값이 바뀌지 않습니다.
- **정렬**: 손을 떼면 블록의 왼쪽 가장자리에 맞춰 멈춥니다. 채널이 반만 보이는 상태로 남지 않습니다.
- **범위**: Builder와 실행(Play, Player) 모두 `grid.cols`까지 스크롤합니다. 블록이 그보다 더 오른쪽에 있으면 마지막 블록까지입니다.
- 안 보이는 위젯도 그대로 있으므로 값이 유지됩니다. 스크롤 위치는 패키지에 저장하지 않으며, 실행 중 페이지나 레이아웃을 바꿔도 유지됩니다.
- **Builder**: 위젯을 선택하고 **Scroll area** 버튼을 누르면 선택을 감싸는 스크롤 영역이 만들어집니다. 바를 둘 빈 줄이 위나 아래에 하나 필요합니다. 안쪽 ID는 바뀌지 않습니다. 캔버스에서는 ◀ ▶, 뱅크 버튼, 휠로 스크롤하고, 계층 패널에서 안 보이는 위젯을 고르면 그 위치로 이동합니다.

**반복 영역** (`repeat`)

같은 블록을 많이 놓아야 할 때 씁니다. 예: 장치 64대 × 존 16개 = 존 버튼 1,024개. 파일과 Builder에는 **첫 번째 블록(템플릿) 하나만** 있고, 나머지 복사본은 불러올 때와 템플릿을 고칠 때마다 다시 만들어집니다. 그래서 존 버튼 하나의 모양이나 스크립트를 고치면 1,024개가 모두 바뀝니다.

```json
{ "id": "dev", "type": "repeat", "col": 0, "row": 0, "cw": 1024, "ch": 7,
  "count": 64, "param": "dev", "start": 1, "across": 1, "down": 2, "spaceCols": 0, "spaceRows": 1,
  "children": [
    { "id": "dev_1", "type": "group", "col": 0, "row": 0, "cw": 32, "ch": 3, "params": { "dev": 1 },
      "children": [
        { "id": "dev_1_title", "type": "label", "col": 0, "row": 0, "cw": 32, "ch": 1,
          "style": { "text": "DEVICE $dev", "align": "left" } },
        { "id": "dev_1_zone", "type": "repeat", "col": 0, "row": 1, "cw": 32, "ch": 2,
          "count": 16, "param": "zone", "start": 1, "across": 8, "down": 2,
          "names": ["1층 로비", "1층 사무실", "1층 회의실", "…", "엘리베이터"],
          "children": [
            { "id": "dev_1_zone_1", "type": "group", "col": 0, "row": 0, "cw": 4, "ch": 1, "params": { "zone": 1 },
              "children": [
                { "id": "dev_1_zone_1_button", "type": "button", "mode": "toggle", "col": 0, "row": 0, "cw": 4, "ch": 1,
                  "style": { "text": "$zoneName" },
                  "on": { "change": "send amp \"ZONE $dev $zone $value\\n\"" } } ] } ] } ] } ] }
```

| 키 | 설명 | 기본값 |
|---|---|---|
| `count` | 복사본 수(템플릿 포함), 1~1024 | 4 |
| `param` | 복사본 번호를 담는 그룹 변수 이름. 안쪽 스크립트와 글자에서 `$dev`로 읽습니다 | `"n"` |
| `start` | 첫 번째 복사본의 번호. 다음 복사본은 1씩 커집니다 | 1 |
| `across`, `down` | 뱅크 하나에 놓을 블록 수(가로 × 세로). 뱅크는 오른쪽으로 이어집니다 | `count`, 1 |
| `spaceCols`, `spaceRows` | 블록 사이에 비워 둘 칸 수 | 0 |
| `numbering` | 다른 반복 영역의 템플릿 안에 있을 때 번호 매기는 방식: `restart` = 바깥 복사본마다 `start`부터 다시 \| `continue` = 앞 복사본에 이어서 (장치 1은 존 1–16, 장치 2는 17–32, 장치 64는 1009–1024). 번호(`$zone`)만 이어지고, id는 복사본 안 번호를 그대로 씁니다 (`dev_2_zone_1`의 `$zone`은 17) | `restart` |
| `bankCols` | 뱅크 하나의 최소 폭(열). 블록보다 넓으면 남은 칸을 비워 두고 다음 뱅크는 그 뒤에서 시작합니다. 예: `across` 4, `down` 2, `bankCols` 32면 32열 스크롤 페이지마다 왼쪽 절반에 존 8개 | 0 (블록만큼) |
| `names` | 복사본마다의 이름(텍스트 목록, 1번째가 복사본 1). 글자에서 `$<param>Name`(`$zoneName`)으로 읽습니다. 이름이 없는 복사본은 번호를 씁니다. 텍스트라서 스크립트 변수는 아닙니다 | 없음 |
| `children` | 템플릿 하나. 그룹이 아니면 불러올 때 그룹으로 감쌉니다 | |

- **크기 맞춤**: 템플릿 그룹(안쪽 격자 `grid`가 없을 때)은 안에 든 위젯을 덮는 크기로 자동으로 맞춰집니다. 그래서 존 버튼 폭만 2칸 → 4칸으로 바꾸면 존 블록, 존 반복 영역, 장치 블록, 장치 반복 영역이 모두 따라 넓어집니다. 한 줄의 존 수는 존 반복 영역의 `across`입니다.
- **배치**: 복사본 i(0부터)는 뱅크 `i ÷ (across × down)` 안에서 왼쪽→오른쪽, 위→아래 순서로 놓입니다. 뱅크 하나의 폭은 `across × (블록 폭 + spaceCols)`입니다. `cw`, `ch`는 복사본을 모두 덮는 크기로 자동으로 정해집니다.
- **스크롤 영역과 함께**: 스크롤 영역의 보이는 폭을 뱅크 폭과 같게 하면 뱅크 버튼 하나가 장치 한 페이지입니다. 위 예에서 32열 화면에 장치 2대(1 × 2)씩, 64대는 32페이지입니다. 뱅크 버튼이 많으면 버튼을 좁히고 스크롤바를 짧게 해서 바에 모두 넣습니다. 스크롤 영역은 복사본 하나하나를 블록으로 보므로 화살표와 스와이프가 복사본 가장자리에 맞춰 멈추고, `bankLabel: range`면 뱅크 이름이 `1–4`, `5–8`처럼 복사본 번호 범위가 됩니다.
- **ID**: 템플릿은 `<반복 영역 ID>_<start>`(`dev_1`)이고 안쪽 ID는 그 뒤에 붙습니다(`dev_1_title`). 복사본 n은 번호만 바뀝니다(`dev_7`, `dev_7_title`). 템플릿 안의 반복 영역도 따라갑니다(`dev_7_zone_16_button`). 불러올 때 템플릿 ID가 이 규칙과 다르면 맞춰 바꿉니다.
- **복사본 값**: 복사본은 각자 값을 가집니다(존 버튼 1,024개가 따로 켜지고 꺼짐). 스크립트는 템플릿의 것을 그대로 쓰고, `$dev`, `$zone`만 복사본마다 다릅니다.
- **장치 ID로 제어**: RS-422 데이지 체인처럼 연결 하나에 장치가 여럿 물린 경우, `devices`에는 연결 하나만 두고 명령 안에 `$dev`를 넣습니다.
- **Builder**: 블록(또는 여러 위젯)을 선택하고 **Repeat**를 누르면 그 블록을 4번 보여 주는 반복 영역이 만들어집니다. 위젯이 여럿이거나 그룹이 아니면 먼저 그룹으로 묶습니다. 번호 이름은 그룹의 첫 번째 숫자 변수(`ch` 등)를 씁니다. 개수와 배치는 인스펙터에서 바꿉니다. 캔버스와 계층 창에서는 템플릿만 고를 수 있고(계층 창에는 `dev (repeat x64)`와 템플릿 한 줄), 복사본에는 위젯을 놓을 수 없습니다. 템플릿의 위치는 반복 영역이 정하므로 옮겨도 제자리로 돌아오고, 크기는 바꿀 수 있습니다. 반복 영역 자체를 Ungroup하면 복사본이 모두 보통 위젯으로 풀립니다.

**표준 위젯 (예정)**

장치 제어 현장에서 어디에나 있는 부품은 **기본 제공 위젯**으로 만듭니다. 사용자가 버튼을 조합해 만들 필요 없이 끌어다 놓으면 바로 동작합니다.

| 분야 | 표준 위젯 |
|---|---|
| 영상 | 프로젝터(전원, 셔터, 입력 선택), 디스플레이/TV, 전동 스크린(▲ ■ ▼), 매트릭스 스위처, 카메라 PTZ |
| 오디오 | 볼륨 페이더(레벨, 뮤트, 미터), 로터리 엔코더, 채널 스트립, EQ, 마이크 |
| 조명 | 디머, RGB/컬러, 씬 프리셋, DMX 채널 |
| 공통 | 선택 그룹(하나만 켜지는 버튼 묶음), 매크로/씬 버튼, 레벨 미터, 값 표시, 시계/타이머, 페이지 이동 |

표준 위젯은 **장치 프로필**과 연결합니다(4.1). 위젯에서 장치를 고르면 명령과 상태 피드백이 자동으로 채워집니다. 표준 위젯도 블록 크기를 가지며 테마를 따릅니다.

모든 위젯은 **값 하나**를 가집니다(`label`은 텍스트, `image`/`panel`은 없음). 보낼 때는 이 값이 GuiScript의 `$value`가 되고, 받을 때는 이 값이 바뀝니다.

### 5.4 값

```json
"value": { "min": 0, "max": 1, "step": 0, "default": 0 }
```

| 키 | 설명 |
|---|---|
| `min`, `max` | 값 범위. 기본 0~1. `min > max`로 쓰면 방향이 뒤집힙니다. |
| `step` | 0이면 연속값. 예: `step: 1`, `min: 0`, `max: 127`이면 MIDI 값처럼 정수만 나옵니다. |
| `default` | 처음 값. `motion.resetOnDoubleTap`이 켜져 있으면 두 번 탭할 때 이 값으로 돌아갑니다. |

### 5.5 움직임 (페이더/엔코더)

손가락으로 움직일 때 값이 어떻게 바뀌는지 정합니다.

**페이더**

```json
"motion": {
  "touchMode": "relative",
  "sensitivity": 1.0,
  "resetOnDoubleTap": true,
  "sendInterval": 20
}
```

| 키 | 설명 |
|---|---|
| `touchMode` | `jump`: 누른 위치로 값이 바로 이동. `relative`(기본): 누른 위치와 상관없이 끌어간 거리만큼 바뀜. 실수로 값이 튀는 것을 막아 공연/방송 현장에서 안전합니다. |
| `sensitivity` | `relative`에서 끌어간 거리 대비 변화량. 1.0이면 페이더 길이 = 전체 범위. |
| `resetOnDoubleTap` | 두 번 탭하면 `default` 값으로 |
| `sendInterval` | `change` 스크립트를 실행하는 최소 간격(ms, 0~1000). 손을 빠르게 움직여도 장치에 메시지가 몰리지 않게 합니다. 마지막 값은 항상 보냅니다. |

**엔코더**

```json
"motion": {
  "endless": false,
  "angleRange": 270,
  "drag": "vertical",
  "sensitivity": 1.0,
  "acceleration": true,
  "resetOnDoubleTap": true,
  "sendInterval": 20
}
```

| 키 | 설명 |
|---|---|
| `endless` | `false`: 끝이 있는 노브(min~max에서 멈춤). `true`: 무한 회전 엔코더. 값이 min/max를 넘으면 반대쪽으로 넘어가고, 스크립트에 변화량 `$delta`도 전달됩니다. |
| `angleRange` | 끝이 있는 노브가 그려지는 회전 각도(30~360). 기본 270°. |
| `drag` | `vertical`(기본): 위/아래로 끌기. `horizontal`: 좌/우로 끌기. `circular`: 노브를 따라 원을 그리며 돌리기. 작은 노브는 원을 그리기 어려워서 `vertical`이 기본입니다. |
| `sensitivity` | 1.0이면 200 논리 픽셀을 끌 때 전체 범위(무한 엔코더는 한 바퀴). |
| `acceleration` | 빠르게 돌리면 더 많이 바뀝니다. 넓은 범위를 빨리 움직일 때 편합니다. |
| `resetOnDoubleTap`, `sendInterval` | 페이더와 같음 |

### 5.6 모양: 테마, 스타일 이름, 위젯 스타일

고객마다 다른 디자인을 위해 모양을 세 단계로 정합니다. 위에서부터 먼저 찾은 값을 씁니다.

1. 위젯의 `style` (그 위젯 하나)
2. 위젯의 `class`가 가리키는 `styles`의 항목 (같은 이름을 붙인 위젯 전부)
3. 패키지의 `theme` (전체)

**테마**

```json
"theme": {
  "background": "#1E1E1E",
  "surface": "#2E3036",
  "primary": "#3A7BD5",
  "secondary": "#F5A623",
  "text": "#FFFFFF",
  "textDim": "#A0A4AC",
  "border": "#4A4D55",
  "ok": "#4CD964",
  "warning": "#FFCC00",
  "danger": "#E53935",
  "fontSize": 18,
  "fontWeight": "normal",
  "textOutline": 0,
  "textOutlineColor": "#000000",
  "textShadow": 0,
  "textShadowColor": "#000000A0",
  "textShadowBlur": 0,
  "radius": 6,
  "buttonLook": "2D",
  "gap": 8,
  "padding": 16,
  "panel": {
    "background": "#1B2430", "border": "#3A7BD5", "borderWidth": 1, "radius": 4, "padding": 8,
    "titleHeight": 36, "titleBackground": "#1F5F8B", "titleColor": "#FFFFFF", "titleFontSize": 18
  }
}
```

| 키 | 쓰는 곳 |
|---|---|
| `background` | 페이지 배경 |
| `surface` | 꺼진 버튼 바탕, 노브 몸체, 페이더 트랙 |
| `primary` | 강조색: 켜진 버튼, 페이더 채움, 노브 호 |
| `secondary` | 두 번째 강조색: 2중 엔코더의 안쪽 노브 |
| `text`, `textDim` | 글자색 |
| `ok` | LED 색 |
| `fontSize`, `radius` | 기본 글자 크기, 모서리 둥글기 |
| `buttonLook` | 버튼 모양: `2D`(평면, 기본) \| `3D`(입체: 그림자, 아래쪽 두께, 위가 밝고 아래가 어두운 면. 켜지면 눌려 들어간 모양). Builder에서 아무것도 선택하지 않았을 때 Theme의 "Button look" |
| `gap`, `padding` | 그리드의 기본 칸 간격과 바깥 여백 (5.2) |
| `panel.*` | 패널 바탕, 테두리, 안쪽 여백, 제목 띠 |

패키지에는 바꾼 키만 저장합니다. 빠진 키는 기본 테마 값입니다. 기본값은 `shared/gui_core/gui_theme.gd`에 있습니다.

**스타일 이름**

```json
"styles": {
  "danger": { "textColor": "#E53935" },
  "big":    { "fontSize": 28 }
}
```

위젯에 `"class": "danger"`라고 적으면 그 값을 씁니다. 예를 들어 빨간 ON 글자 버튼을 한 번에 바꿀 수 있습니다.

**위젯 스타일 키** (지금 렌더러가 쓰는 것)

| 키 | 위젯 | 테마 기본값 |
|---|---|---|
| `text` | button, label | — |
| `color` | button, fader, encoder, dual_encoder 바깥 (강조색), led (켜진 색) | `primary` (led는 `ok`) |
| `innerColor` | dual_encoder 안쪽 | `secondary` |
| `background` | button, fader, encoder, panel, group | `surface` (panel은 `panel.background`) |
| `textColor` | button, label | `text` |
| `badge` | button. 왼쪽 위 모서리의 작은 글자(`$zone`처럼 그룹 매개변수 사용 가능). 글자색은 `textColor`를 조금 흐리게 | 없음 |
| `fontSize` | button, label | `fontSize` |
| `fontWeight` | button, label (`light` \| `normal` \| `bold`) | `fontWeight` (패널 제목은 `panel.titleFontWeight` = `bold`) |
| `textOutline`, `textOutlineColor` | button, label. 글자 외곽선 두께(px, 0 = 없음)와 색 | `textOutline` = 0, `textOutlineColor` = `#000000` |
| `textShadow`, `textShadowColor` | button, label. 글자 그림자(오른쪽 아래로 밀리는 거리 px, 0 = 없음)와 색 | `textShadow` = 0, `textShadowColor` = `#000000A0` |
| `textShadowBlur` | button, label. 그림자 흐림 정도(px, 0 = 선명). 반투명 외곽선을 점점 넓게 여러 겹 겹쳐 그려서 흐리게 보이게 합니다. | `textShadowBlur` = 0 |
| `radius` | button, panel | `radius` (panel은 `panel.radius`) |
| `look` | button | `buttonLook` (`2D` \| `3D`) |
| `borderColor`, `borderWidth` | panel | `panel.border`, `panel.borderWidth` |
| `image`, `font` | image, (예정) 이미지 스킨, 글꼴 | — |

상태별 모양(눌림, 선택됨, 비활성, 오프라인)과 이미지 스킨은 예정입니다.

**이미지 경로**: `style.image`는 패키지 파일이 있는 폴더 기준 상대 경로이거나 절대 경로입니다. Builder의 Browse로 패키지 폴더 안의 파일을 고르면 상대 경로로 저장되고, 다른 폴더로 "다른 이름으로 저장"하면 경로를 새 위치 기준으로 다시 계산합니다. 지금은 이미지가 패키지 옆에 따로 있으므로 패키지를 옮길 때 같이 옮겨야 합니다. zip 패키지(`.guipkg`)가 생기면 이미지가 패키지 안 `assets/`에 들어갑니다(예정).

**기본 글꼴**: Builder와 Player의 모든 글자는 내장된 **Noto Sans KR**로 그립니다(`shared/gui_core/fonts/`, SIL Open Font License, `OFL.txt`). 기기에 설치된 글꼴에 기대지 않으므로 PC, Mac, iOS, Android에서 한글과 영문이 똑같이 보이고 글자 폭도 같습니다. 굵기는 `fontWeight`로 고릅니다: `light`(300), `normal`(400, 기본), `bold`(700). 가변 폰트 파일 하나(약 10MB)에 모든 굵기가 들어 있어서, 굵기를 더 추가해도 파일은 늘지 않습니다. 패키지에 다른 글꼴을 넣는 기능(`font` 키, zip 패키지의 `assets/fonts/`)은 예정입니다.

### 5.7 그룹 (계층 구조)

믹서 채널처럼 같은 구성이 반복되는 화면을 위한 기능입니다. 페이더 1개, EQ 엔코더 3개, MUTE/AUX 버튼을 `ch1` 그룹으로 묶고 복제해서 `ch2`, `ch3` …을 만듭니다.

```json
{
  "id": "ch1", "type": "group",
  "col": 1, "row": 0, "cw": 1, "ch": 6,
  "grid": { "cols": 2, "rows": 12, "gap": 4 },
  "params": { "ch": 1 },
  "children": [
    { "id": "ch1_eq_hi", "type": "encoder", "col": 0, "row": 0, "cw": 2, "ch": 2 },
    { "id": "ch1_mute",  "type": "button",  "col": 0, "row": 6, "cw": 1, "ch": 1 },
    { "id": "ch1_aux",   "type": "button",  "col": 1, "row": 6, "cw": 1, "ch": 1 },
    { "id": "ch1_fader", "type": "fader",   "col": 0, "row": 7, "cw": 2, "ch": 5,
      "on": { "change": "set $level = round($value * 255)\nsend mixer1 \"SET CH$ch VOL $level\\n\"" } }
  ]
}
```

| 키 | 설명 |
|---|---|
| `children` | 그룹에 담긴 위젯. 칸은 **그룹의 그리드 기준**입니다(5.2). 그룹을 옮기면 함께 움직입니다. 그룹 안에 그룹을 넣을 수 있습니다. |
| `grid` | (선택) 그룹 안의 그리드. 없으면 그룹이 차지한 칸과 같은 그리드입니다. 그룹 안에서는 블록 크기 제한이 없습니다. |
| `params` | 그룹 변수. 그룹 안 모든 위젯의 스크립트에서 읽기 전용 변수(`$ch`)로 쓸 수 있습니다. 바깥 그룹의 변수도 보이며, 이름이 같으면 안쪽 그룹이 이깁니다. Builder의 Group은 새 그룹에 `{"ch": 1}`을 넣습니다. 위젯 하나만 골라 Group해도 되므로 버튼 하나도 채널이 될 수 있습니다. 스크롤 영역 안 블록에 숫자 변수가 하나도 없으면 뱅크 버튼 범위는 왼쪽부터 센 블록 순서로 만듭니다. |
| `style.background` | (선택) 그룹 배경색. 없으면 그룹은 화면에 보이지 않습니다. |

**복제 규칙** (Builder의 Duplicate)
- ID 끝의 숫자를 다음 빈 번호로 바꿉니다. 안쪽 위젯 ID에 들어 있는 그룹 이름도 같이 바뀝니다: `ch1` → `ch2`, `ch1_fader` → `ch2_fader`.
- 그룹 이름이 들어 있지 않은 안쪽 ID(`encoder3` 등)는 새 빈 이름을 받습니다. 그래서 Builder는 그룹 위에 놓은 위젯에 `ch1_encoder1`처럼 그룹 이름을 앞에 붙입니다.
- `params`의 숫자는 번호가 바뀐 만큼 커집니다: `ch: 1` → `ch: 2`. 스크립트는 그대로 복사됩니다. 그래서 `$ch`를 쓰는 스크립트는 고치지 않아도 다음 채널을 제어합니다.
- 복제본은 원본 오른쪽에서 가장 가까운 빈칸에 놓입니다. 빈칸이 없으면 바로 오른쪽에 놓고 겹침을 빨간색으로 표시합니다.
- **Group**은 선택한 블록들이 차지한 칸을 감싸는 그룹을 만듭니다(같은 바깥 그리드에 있는 블록만). 이때 안쪽 위젯 ID 앞에 그룹 이름을 붙입니다(`button1` → `group1_button1`). 그래서 복제하면 세트 전체가 함께 번호를 올립니다(`group2`, `group2_button1`).
- 그룹 파라미터는 글자에도 쓸 수 있습니다. 버튼·라벨의 `text`나 패널 `title`에 `CH$ch`라고 쓰면 그룹의 `ch` 값으로 바뀌어 `CH1`로 보이고, 복제하면 `CH2`가 됩니다. 정수는 `.0` 없이 표시합니다. 그룹에 없는 이름은 적힌 그대로 보입니다.
- 그룹이나 패널의 ID를 바꾸면 안쪽 ID 앞의 이름도 함께 바뀝니다(`group1` → `ch1`이면 `group1_fader1` → `ch1_fader1`). 그래서 이름을 바꾼 뒤 복제해도 세트 전체가 함께 번호를 올립니다.
- **계층 창 삭제**: 계층 창에서 줄을 선택하고 Delete(Backspace)를 누르면 삭제합니다. 화면 밖에 있어 캔버스에서 클릭할 수 없는 블록도 지울 수 있습니다. 삭제 후에는 같은 목록의 바로 위 줄이 선택되어 이어서 지울 수 있습니다.
- **계층 창 드래그**: 줄 사이에 놓으면 순서가 바뀌고, 패널이나 그룹 위에 놓으면 그 안으로 들어갑니다. 밖으로 꺼낼 때도 같습니다. 새 그리드에서 원래 칸이 비어 있으면 그대로, 아니면 가장 가까운 빈칸에 놓습니다(빈칸이 없으면 옮기지 않고 알려 줍니다). 그룹이나 패널 안으로 들어가면 ID 앞에 그 이름이 붙습니다.
- 여러 블록 선택: 빈 곳에서 끌어 사각형을 그리면 닿는 블록이 모두 선택됩니다(Shift를 누르면 추가). Shift+클릭, Ctrl/Cmd+A(같은 그리드 전체)도 됩니다. **Ungroup**은 그룹을 풀어 안쪽 블록을 바깥 그리드의 같은 자리에 놓습니다.

### 5.8 이전 형식(픽셀) 바꾸기

`formatVersion: 1` 파일은 위젯을 픽셀(`x, y, w, h`)로 놓았습니다. 불러올 때 레이아웃마다 칸 하나가 약 120 픽셀인 그리드(간격·여백 0)를 만들고, 각 위젯을 가장 가까운 칸으로 바꿉니다. 반올림 때문에 겹친 블록은 Builder가 빨간색으로 보여 주므로 손으로 정리합니다. 저장하면 `formatVersion: 2`가 됩니다.

### 5.9 누르면 하는 일 (`action`)

`button`과 `image`는 스크립트 없이 페이지 이동이나 앱 종료를 할 수 있습니다. Inspector의 "When pressed"에서 고릅니다.

```json
"action": { "type": "page", "page": "input" }   // 눌렀을 때 그 페이지(id)로 이동
"action": { "type": "quit" }                    // 앱 종료 (Builder의 Play에서는 Play 창만 닫음)
```

- `press` 이벤트에서 실행됩니다. `on`의 스크립트와 함께 쓸 수 있습니다.
- 없는 페이지를 가리키면 아무 일도 하지 않습니다. 페이지를 삭제하면 그 페이지로 가던 `action`은 지워집니다.

### 5.10 에셋 (`assets`)

장치 존 영역, 채널 스트립처럼 여러 페이지에 넣을 블록을 패키지 안에 보관합니다.

```json
"assets": [
  { "name": "Device zones", "widgets": [ { "id": "zones", "type": "scroll", "col": 0, "row": 11, "cw": 32, "ch": 9, … } ] }
]
```

| 키 | 설명 |
|---|---|
| `name` | Builder의 Assets 목록에 보이는 이름. 같은 이름으로 다시 저장하면 바뀝니다. |
| `widgets` | 블록들(페이지의 `widgets`와 같은 형식). 반복 영역은 템플릿만 들어 있습니다. |

- **Builder**: 블록을 선택하고 **Save as asset**을 누르면 이름을 묻고 저장합니다. 왼쪽 **Assets** 목록에서 이름을 누르면 지금 페이지에 넣고, `x`는 목록에서만 지웁니다(이미 넣은 것은 그대로, Undo로 되돌릴 수 있음).
- **기본 에셋**: Builder의 Assets 목록 맨 위에는 모든 프로젝트에 나오는 기본 에셋이 있습니다(`gui-builder/library/builtin_assets.json`, 지울 수 없음): `Speaker zones (spk_zone)` (64장치 × 16존 = 존 1–1024), `선번장 (spk_list)`. 존 버튼이 든 에셋을 넣을 때 패키지에 `outputs`가 없으면 기본 8색을 함께 넣습니다.
- **넣을 때**: 저장할 때의 칸이 비어 있으면 그 자리에, 아니면 가장 가까운 빈칸에 놓습니다. 자리가 없으면 그 칸에 놓고 겹침을 빨갛게 보여 줍니다.
- **ID**: 붙여넣기(Paste)처럼 새 ID를 받습니다. 바깥부터 번호가 붙고 안쪽은 따라갑니다: `zones` → `zones1`, `dev` → `dev1`, `dev_7_zone_16_button` → `dev1_7_zone_16_button`. 그래서 넣은 블록마다 따로 동작합니다. 그룹 변수(`$dev`, `$zone`)는 그대로라 같은 장치를 가리킵니다. 같은 컨트롤을 여러 페이지에서 공유하려면 Copy와 **Paste linked**를 씁니다.

### 5.11 스피커 존 데이터와 설정 (`zones`, `outputs`, `setup`)

존마다 데이터를 가집니다. 존 번호는 패키지 전체에서 하나뿐입니다 (장치 1 = 1–16, 장치 2 = 17–32 …, 5.9의 `numbering: continue`).

```json
"outputs": [ { "name": "OUT 1", "color": "#B3201E" }, { "name": "OUT 2", "color": "#D9731F" } ],
"zones": { "17": { "out": 2 } }
```

| 키 | 설명 |
|---|---|
| `outputs` | 출력 채널 목록. n번째가 OUT n. 페이지에 그 출력의 색 버튼(`pick:out`)이 있으면 그 버튼의 Color(켜진 색)가 우선합니다. `color` = 그 출력의 색, `text`(선택) = 그 색 위의 글자색 (없으면 밝은 색엔 검정, 어두운 색엔 흰색) |
| `zones` | 존 번호(문자열) → 데이터. `out` = 기본 출력 채널(1–8). `groups` = 속한 그룹 번호 목록 (여러 개 가능). `map` = 선번장에 놓인 위치 목록 `[{"col", "row"}]` (선번장 안쪽 칸, 같은 존이 여러 곳에 놓일 수 있음). 설치위치(건물·층·구역)는 다음 단계에서 추가합니다. 데이터가 없는 존은 적지 않습니다 |

버튼의 `setup` 키로 역할을 정하면 스크립트 없이 함께 동작합니다 (Player와 Play 창에서):

| `setup` | 동작 |
|---|---|
| `mode:out`, `mode:group`, `mode:area`, `mode:info` | 설정 메뉴. 한 번에 하나만 켜지고, 켜진 것을 다시 누르면 꺼집니다 |
| `pick:out` | 출력 색 버튼. 번호는 그룹 매개변수 `$ch`. `mode:out`일 때만 선택되고, 한 번에 하나 |
| `pick:group` | 그룹 버튼. 번호는 그룹 매개변수 `$grp` (없으면 `$ch`). 토글 버튼으로 만듭니다. `mode:group`일 때만 선택되고, 한 번에 하나. 선택된 버튼을 다시 누르면 선택이 풀립니다. 그룹이 선택되어 있는 동안 그 그룹에 속하지 않은 존은 흐리게 보입니다. 설정 메뉴가 없는 페이지(메인)에서는 보통 토글입니다: 켜면 그 그룹의 존이 모두 선택(밝게)되고, 끄면 해제됩니다 (켜져 있는 다른 그룹에도 속한 존은 그대로) |
| `zone` | 존 버튼. 번호는 그룹 매개변수 `$zone`. `mode:out`에서 누르면 선택된 출력을 `out`에 저장합니다 (다른 출력이 있던 존은 새 출력으로 바뀜). 이미 같은 출력인 존을 누르면 그 값을 지웁니다. `mode:group`에서 누르면 선택된 그룹에 넣고, 이미 들어 있으면 뺍니다 (한 존이 여러 그룹에 들 수 있음). 출력이 있는 존 버튼은 항상 그 출력 색으로 칠해지고, 왼쪽 위에 출력 번호가 작게 표시됩니다 (Builder에서도) |
| `map` (스크롤 영역) | 선번장. 처음엔 비어 있고, 놓인 존은 그 존의 `map` 위치에 존 버튼으로 보입니다. `mode:area`(지역설정)에서 존 버튼을 끌어 빈 칸에 놓으면 위치가 저장되고 원래 버튼은 그대로 남습니다. 놓인 존을 다시 끌면 옮겨지고, 선번장 밖에 놓으면 빠집니다. 다른 존과 겹치는 칸에는 놓을 수 없습니다. 메인 페이지처럼 설정 메뉴(`mode:*`)가 없는 페이지의 선번장은 같은 배치를 보여주기만 하고 (편집 안 됨), 놓인 존은 보통 토글 버튼으로 동작합니다 (꺼져 있으면 출력 색을 아주 어둡게, 선택하면 출력 색으로 밝게). 놓인 존 버튼은 설정 페이지의 존 버튼(`zone`)을 본뜨며, `$zone` = 존 번호, `$dev` = 장비 번호(16존씩)입니다. 가로 위치는 존 버튼 너비(4칸) 단위로 맞춰집니다 |
| `arrange` | 자동배열. 선번장을 비우고, 출력이 있는 존만 존 1부터 차례로 왼쪽→오른쪽, 줄이 차면 다음 줄로 놓습니다. 출력이 바뀌면 새 줄에서 시작하고, 페이지의 마지막 줄을 넘으면 다음 페이지로 갑니다. 선번장이 차면 나머지는 놓지 않습니다 |
| `clear` | RESET. 선번장을 비웁니다 (모든 존의 `map`을 지움). 출력 등 다른 존 데이터는 그대로 |

출력설정 순서: 출력설정(`mode:out`) → 색 버튼 하나(`pick:out`) → 존 버튼들(`zone`)을 누르면 그 색으로 바뀌고 채널이 저장됩니다. Builder의 Play 창에서 한 설정은 창을 닫을 때 프로젝트의 `zones`로 들어가고 파일에 바로 저장됩니다 (Undo 한 번으로 되돌릴 수 있음). Player에서는 아직 메모리에만 있고, 저장/취소/불러오기(DEV ↔ PC)는 다음 단계입니다.

## 6. 보내기: 이벤트 → GuiScript

```json
"on": {
  "change":  "set $level = round(scale($value, 0, 1, 0, 255))\ndmx light1 1 ($level)",
  "release": "log \"fader released\""
}
```

- 키는 5.3의 이벤트 이름, 값은 GuiScript 텍스트입니다.
- 스크립트가 받는 읽기 전용 변수:

| 변수 | 타입 | 제공하는 위젯 |
|---|---|---|
| `$value` | 숫자 (label은 텍스트) | 값이 있는 모든 위젯. 부분이 있는 위젯은 그 부분의 값 |
| `$delta` | 숫자 | `encoder` (`endless: true`) |
| `$<param>` | 숫자 | 그룹 안의 위젯 (5.7의 `params`) |

`$delta`는 아직 항상 0입니다. 이 변수들은 GuiScript 검증 시 `ValidationContext.ContextVariables`로 넘깁니다. 장치와 페이지 목록도 패키지에서 채워 넘깁니다.

## 7. 받기: 장치 메시지 → 위젯 값

받는 쪽은 스크립트가 아니라 **규칙**으로 정합니다. "이 장치에서 이런 메시지가 오면 이 위젯 값을 이렇게 바꾼다"만 적습니다.

```json
"receive": [
  { "device": "mixer1", "text":  "CH1 VOL {n}",              "value": "$n / 255" },
  { "device": "synth",  "midi":  { "type": "cc", "channel": 1, "number": 7 }, "value": "$n / 127" }
]
```

| 키 | 설명 |
|---|---|
| `device` | 장치 이름 |
| `text` | (`tcp`, `udp`, `serial`) 한 줄 메시지 형식. `{이름}` 자리에 숫자나 글자가 오면 `$이름` 변수로 꺼냅니다. 나머지 글자는 정확히 같아야 합니다. |
| `midi` | (`midi`) `type`: `cc` \| `note` \| `pc`, `channel`, `number`. 받은 값은 `$n`입니다. |
| `value` | 새 위젯 값을 계산하는 GuiScript **식** 하나(명령 없음). 생략하면 꺼낸 값을 그대로 씁니다. 결과는 `min~max`로 잘립니다. |

규칙은 위에서부터 검사하고, 맞는 규칙이 여러 개면 모두 적용합니다. 다른 프로토콜(hex, DMX 입력 등)은 필요해질 때 추가합니다.

### 7.1 에코 방지 (필수 규칙)

1. **수신으로 값이 바뀌면 `change` 스크립트를 실행하지 않습니다.** 화면만 바뀝니다. 그렇지 않으면 앱 → 믹서 → 앱 → 믹서 … 로 메시지가 끝없이 오갑니다.
2. **사용자가 위젯을 만지는 동안 들어온 값은 무시합니다.** 손을 떼면 마지막으로 받은 값을 적용합니다. 손가락 아래에서 페이더가 튀는 것을 막습니다.

## 8. 전체 예시

```json
{
  "format": "guipkg",
  "formatVersion": 2,
  "meta": { "name": "Studio A", "author": "Jimmy", "created": "2026-10-04T10:00:00Z" },
  "theme": { "primary": "#22D3EE", "panel": { "titleBackground": "#0E4A6E" } },
  "styles": { "danger": { "textColor": "#E53935" } },
  "devices": {
    "mixer1": { "protocol": "tcp", "host": "192.168.0.10", "port": 5000 },
    "light1": { "protocol": "artnet", "host": "192.168.0.50", "universe": 0 }
  },
  "layouts": [
    {
      "id": "layout1", "name": "Tablet",
      "screen": { "width": 1280, "height": 800, "orientation": "landscape", "fit": "keep", "background": "#1E1E1E" },
      "grid": { "cols": 12, "rows": 8 },
      "pages": [
        {
          "id": "main",
          "name": "메인",
          "widgets": [
            {
              "id": "ch1_fader", "type": "fader",
              "col": 0, "row": 0, "cw": 1, "ch": 4,
              "value": { "min": 0, "max": 1, "step": 0, "default": 0.75 },
              "motion": { "touchMode": "relative", "sensitivity": 1.0, "resetOnDoubleTap": true, "sendInterval": 20 },
              "on": { "change": "set $level = round($value * 255)\nsend mixer1 \"SET CH1 VOL $level\\n\"" },
              "receive": [ { "device": "mixer1", "text": "CH1 VOL {n}", "value": "$n / 255" } ]
            },
            {
              "id": "ch1_mute", "type": "button", "mode": "toggle",
              "col": 0, "row": 4, "cw": 1, "ch": 1, "class": "danger",
              "style": { "text": "MUTE" },
              "on": { "change": "if $value > 0\n    send mixer1 \"MUTE CH1 ON\\n\"\nelse\n    send mixer1 \"MUTE CH1 OFF\\n\"\nend" },
              "receive": [ { "device": "mixer1", "text": "CH1 MUTE {n}" } ]
            },
            {
              "id": "dimmer", "type": "encoder",
              "col": 2, "row": 0, "cw": 2, "ch": 2,
              "value": { "min": 0, "max": 255, "step": 1, "default": 0 },
              "motion": { "endless": false, "angleRange": 270, "drag": "vertical", "sensitivity": 1.0, "acceleration": true },
              "on": { "change": "dmx light1 1 ($value)" }
            },
            {
              "id": "go_scene2", "type": "button", "mode": "momentary",
              "col": 10, "row": 7, "cw": 2, "ch": 1,
              "style": { "text": "Scene 2" },
              "on": { "press": "page \"scene2\"" }
            },
            {
              "id": "screen", "type": "panel", "title": "전체 스크린",
              "col": 5, "row": 0, "cw": 2, "ch": 4,
              "grid": { "cols": 1, "rows": 3 },
              "children": [
                { "id": "screen_up",   "type": "button", "col": 0, "row": 0, "cw": 1, "ch": 1, "style": { "text": "▲" } },
                { "id": "screen_stop", "type": "button", "col": 0, "row": 1, "cw": 1, "ch": 1, "style": { "text": "■" } },
                { "id": "screen_down", "type": "button", "col": 0, "row": 2, "cw": 1, "ch": 1, "style": { "text": "▼" } }
              ]
            }
          ]
        },
        { "id": "scene2", "name": "장면 2", "widgets": [] }
      ]
    }
  ]
}
```

## 9. 정해지지 않은 것

- 패키지를 Player로 보내는 방법 (로컬 파일 / 서버 / 앱에 포함)
- 프로토콜별 장치 설정 키
- 현장에서 장치 주소를 바꾸는 Player 설정 화면
- 상태별 모양(눌림, 선택됨, 비활성, 오프라인)과 이미지 스킨
- 칸 수가 다른 레이아웃으로 블록을 자동으로 다시 쌓는 규칙(reflow)
- 장치 프로필 형식과 표준 위젯 목록 (4.1, 5.3)
- 사용자 컴포넌트 라이브러리와 페이지 템플릿 저장 형식
- 레이아웃 사이에서 구조 변경(복제, 그룹)을 맞춰 주는 도구
- 위젯 여러 개를 한 번에 바꾸는 스크립트 명령 (예: `set.widget ch1_fader 0.5`)이 필요한지
