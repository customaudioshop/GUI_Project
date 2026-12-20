# GUI 패키지 형식 (v0.2 초안)

GUI Builder가 만들고 GUI Player가 실행하는 파일 형식입니다. 화면 크기, 페이지, 위젯, 장치 연결, 위젯 동작(GuiScript)을 모두 담습니다.

- 위젯은 **칸(셀) 그리드 위의 블록**입니다. LEGO처럼 1×1, 2×1, 1×3, 2×2 … 크기의 블록을 원하는 칸에 빈틈 없이 놓습니다(5.2). 픽셀 좌표는 저장하지 않습니다.
- 모양은 **테마**(패키지 전체)와 위젯별 스타일로 정합니다(5.6). 같은 블록 구성으로 고객마다 다른 디자인을 만듭니다.

- 패키지에는 실행 코드가 없습니다. 레이아웃은 JSON이고 동작은 GuiScript 텍스트입니다([GuiScript 명세](GuiScript-spec.md)).
- Builder의 미리보기와 Player는 같은 렌더러(`shared/`)로 이 형식을 그립니다. 그래서 Builder에서 보이는 화면이 Player 화면과 같습니다.
- Player는 불러올 때 JSON 구조와 모든 스크립트를 다시 검증합니다. 오류가 있는 위젯의 스크립트는 실행하지 않습니다.

## 1. 파일 구성

파일은 두 종류입니다.

- **`.guiproj`**: 프로젝트 파일. 2장부터 설명하는 내용 전부를 담은 JSON이고, Builder가 열고 저장하며 Player가 실행합니다. 이미지(`images/`)와 현장 데이터(`data/`)는 이 파일 옆 폴더에 둡니다. 예전 이름 `.guipkg.json` 파일도 열리며, 저장하면 `.guiproj`로 저장됩니다.
- **`.guipkg`**: 배포용 패키지(예정). 프로젝트와 폴더를 하나로 묶은 zip입니다.

`.guipkg`의 구성은 다음과 같습니다.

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
  "meta":    { "name": "Studio A Mixer", "version": "1.0.0", "author": "Jimmy", "created": "2026-10-04T10:00:00Z" },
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
| `meta` | 프로젝트 이름(`name`), 버전(`version`, 예 `"1.0.3"`), 만든 사람, 만든 시각. 동작에는 영향이 없습니다. 이름과 버전은 Builder 도구막대의 **Project**에서 고치고, Builder·Play·Player 제목줄과 로그인 창에 `P-96 (V 1.0.0)`처럼 보입니다(버전이 없으면 이름만). 패키지 형식의 버전인 `formatVersion`과는 다릅니다. |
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
| `button` | Basic | 1×1 | 1×1 ~ 4×4 (가로·세로 1칸 단위) | 0/1 | `press`, `release`, `change` | `mode`: `momentary`(누르는 동안 1) \| `toggle`(누를 때마다 0↔1). `radio`: 이름(예: `"weekday"`). 같은 페이지에서 `radio` 이름이 같은 버튼은 **하나만 켜집니다**. 누르면 그 버튼이 켜지고 나머지는 꺼지며(`change` 0이 나감), 켜진 버튼을 다시 눌러도 켜진 채입니다. `colorFrom`: `radio` 이름. 이 버튼을 켜는 순간 그 묶음에서 켜져 있던 버튼에 **묶이고**, 켜진 동안 그 버튼의 `color`로 보입니다. 나중에 묶음의 선택이 바뀌어도 색은 그대로입니다(예: 재난설정일 때 켠 GPI 1은 화재설정으로 바꿔도 녹색). 다른 버튼에 묶인 채 켜져 있을 때 누르면 꺼지지 않고 지금 켜진 버튼으로 다시 묶입니다(예: 재난 GPI 1을 화재설정에서 누르면 화재 빨간색). 지금 켜진 버튼에 묶여 있을 때 누르면 꺼지고 묶임이 풀립니다. 묶임은 페이지를 옮겨도 남습니다. 묶인 버튼이 없으면 자기 `color`입니다. `showWith`: 버튼 id(쉼표로 여러 개). 그 버튼이 **모두 켜져 있을 때만** 이 위젯이 보입니다(예: 유형선택·세부선택·언어는 `fire_mode1`(화재설정)이 켜졌을 때만, 재난·MACRO에서는 숨음). 버튼 외에 라벨에도 쓸 수 있습니다. `hideWith`: 버튼 id(쉼표로 여러 개). 그 버튼이 **모두 켜져 있으면 숨습니다**(예: GPI·건물번호·층번호는 `fire_mode1,fire_type1` — 화재설정이면서 R형일 때만 숨고, P형이거나 재난·MACRO이면 보임). `showWith`와 함께 쓰면 둘 다 맞아야 보입니다. **Builder 편집 화면에서는 `showWith`·`hideWith`·`showEngaged`와 상관없이 모든 위젯이 보입니다**(블록은 겹치지 않으므로 모두 들어감). 그래야 숨는 위젯도 고르고 고칠 수 있습니다. 실제로 숨고 보이는 것은 Play와 Player에서 확인합니다. `textWhen`: 줄마다 `버튼 id: 글자`. 그 버튼이 켜져 있으면 위젯의 글자가 그 글자로 바뀝니다(위 줄부터 보고 처음 맞는 줄. id는 쉼표로 여러 개 가능 = 모두 켜졌을 때). 맞는 줄이 없으면 자기 `text`입니다(예: FIRE_MACRO의 `건물` 라벨은 `fire_mode0: 입력`, `fire_mode2: ON` → 재난설정이면 입력, MACRO설정이면 ON, 화재설정이면 건물). 버튼·라벨·스크롤에 쓸 수 있습니다. `showWith`·`hideWith`·`showEngaged`의 id는 `@이름`으로 쓸 수도 있습니다: **같은 그룹 안의 위젯**이라는 뜻이고, 반복(repeat) 복사본 안에서는 그 복사본의 것입니다(예: GPI 블록 템플릿의 건물번호에 `@gpi` → `fire_gpis_7_bld`는 `fire_gpis_7_gpi`를 봄). `showEngaged`: `colorFrom` 버튼의 id. 그 버튼이 켜져 있고 **지금 켜진 묶음 버튼에 묶여 있을 때만** 이 위젯이 보입니다(예: GPI 1의 건물번호·층번호는 GPI 1이 지금 선택된 화재설정에 묶여 있을 때만 보이고, 재난설정으로 바꾸면 숨음). `options`: 글자 목록(예: `["타이머", "매크로"]`). 누를 때마다 다음 글자로 바뀌고(끝 다음은 처음), 값은 그 순서 번호(0부터)입니다. 켜짐 색으로 바뀌지 않습니다. `optionsPick`: `step`(기본, 누를 때마다 다음) \| `list`(누르면 버튼 바로 아래에 목록이 펼쳐지고 하나를 눌러 고름. 아래 자리가 없으면 위로. 목록 밖 클릭이나 Esc는 닫기만 함). 값이 -1이면 고른 것이 없고 버튼 자기 글자가 보입니다(예: 차임파일). `displayOnly`: `true`면 **보여 주기만 하는 버튼**입니다. 눌러도 아무 일도 없고(터치는 뒤로 지나감), 글자·색은 그대로 보입니다(예: 매크로 편집의 FUNCTION). `input`: `number`면 숫자 입력 버튼입니다. 누르면 버튼 위에 입력칸이 열리고(Enter·다른 곳 클릭 = 적용, Esc = 취소), 휠로 1씩 바뀝니다. 값은 그 숫자(`value.min`~`value.max`로 맞춤, 정수가 아니면 무시)이고 버튼에 그 숫자가 보입니다. 켜짐 색으로 바뀌지 않습니다. `input`: `text`면 글자 입력 버튼입니다(예: 예약이름). 누르면 같은 입력칸이 열리고, 입력한 글자가 버튼에 보입니다. 비우면 버튼 자기 글자가 다시 보입니다. 입력한 글자는 페이지를 옮겨도 남습니다. `inputPattern`: 글자 입력 버튼이 받을 글자의 정규식입니다. 입력 전체가 맞아야 받고, 맞지 않으면 원래 글자가 그대로 남습니다(비우기는 항상 됨). 예: IP 주소 `((25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(25[0-5]|2[0-4]\d|1?\d?\d)` (일반설정 > 네트워크의 `gen_ip`). `weekday`: `sun` \| `mon` \| `tue` \| `wed` \| `thu` \| `fri` \| `sat`. 프로그램을 켠 뒤 그 `radio` 묶음이 처음 보일 때 오늘 요일인 버튼이 켜집니다(그 뒤에는 사용자가 고른 것이 유지됨). 팔레트에는 Button 하나만 있습니다(1×1로 놓이고, 캔버스나 인스펙터에서 4×4까지 늘립니다). `style.icon`: `none` \| `up` \| `down` \| `left` \| `right` (화살표) \| `stop` (정지 ■) \| `pause` (일시정지 ❚❚) \| `record` (녹화 ●, 기본 빨간색) \| `rewind` (되감기 ◀◀) \| `ffwd` (빨리 감기 ▶▶) \| `prev` (이전 트랙 ⏮) \| `next` (다음 트랙 ⏭) \| `connect` (플러그와 소켓이 떨어진 모양, 연결 끊김) \| `vol_up` (윈드차임, 오른쪽으로 짧아짐 = 차임 업) \| `vol_down` (윈드차임 좌우 반전 = 차임 다운) \| `mp3` (MP3 파일) \| `input` (외부 입력 →◎) \| `file_prev` (파일 ←) \| `file_next` (파일 →) \| `vu` (레벨미터, 녹·황·적 고정색). `style.iconColor`로 아이콘 색을 바꿀 수 있습니다(기본: 글자색, record는 테마 `danger`). 팔레트의 Arrow ↑↓←→, Stop ■, Pause ❚❚, Record ●, Rewind ◀◀, Fast fwd ▶▶, Prev track ⏮, Next track ⏭는 아이콘만 있는 1×1 버튼이며 ID는 `arrow_up1`, `stop1`, `pause1`, `record1`, `rewind1`, `ffwd1`, `prev1`, `next1` 식입니다. 아이콘과 `text`가 둘 다 있으면 아이콘이 위, 글자가 아래에 놓입니다. **스크립트 공유**: `shareKey`(예: `preset`, `group`)에 같은 이름을 준 버튼끼리는 Builder에서 한 버튼의 보내기 스크립트(`on`)를 고치면 이름이 같은 모든 버튼(모든 페이지)에 같은 스크립트가 들어갑니다. 이름이 없는 버튼은 공유하지 않습니다 |
| `fader` | Basic | 1×3 | 1×2 ~ 1×5, 2×8, 2×1 ~ 4×1, 8×2 | min~max | `change`, `touch`, `release` | 직선 슬라이더. 긴 쪽 방향으로 움직입니다(세로 블록이면 세로 페이더). 아래 "페이더 모양" |
| `fader_meter` | Basic | 2×8 | 2×4 ~ 2×8 | `fader`, `meter` 각각 min~max | `fader`만 `change`, `touch`, `release` | 페이더 + VU 미터(팔레트 이름 "Fader + VU"). 왼쪽 2/3는 세로 페이더, 오른쪽 1/3은 VU 미터입니다. 블록 어디를 만져도 페이더가 움직이고, 미터는 수신한 값만 표시합니다(`meter`에는 `on`이 없음). 이벤트는 `ch1.fader` 식으로 나갑니다. 페이더 모양은 `fader`와 같습니다(아래 "페이더 모양"). 미터 스타일: `style.meterTop`, `style.meterBottom`(미터 위·아래 여백 px, 기본 0), `style.meterWidth`(미터 폭 px, 0 = 오른쪽 1/3 자동), `style.meterRight`(오른쪽 여백 px, 기본 0), `style.segmentGap`(칸 사이 간격 px, 기본 2), `style.meterBackground`(미터 칸 뒤 띠 색, 새 위젯은 `#101113`, 값이 없으면 배경색을 50 % 어둡게). `style.background`는 페이더와 미터를 포함한 블록 전체를 칠합니다, `style.segments`(기본 16), `style.yellowCount`, `style.redCount`, `style.lowColor`(테마 `ok`), `style.warnColor`, `style.peakColor`. 아래 "여러 값을 가진 위젯" |
| `channel` | Basic | 4×2 | 3×2 ~ 6×3 | `button`, `fader`, `meter` 각각 min~max | `button`: `press`, `change`, `release` / `fader`: `change`, `touch`, `release` | 채널 스트립(팔레트 이름 "Channel strip"): 한 카드에 **아이콘, 작은 글자(`style.caption`, 예 INPUT)와 램프, 큰 글자(`style.text`, 예 IN), 가로 페이더, 가로 VU 미터**가 있습니다. 위젯 이름: 이벤트는 `<id>.button`, `<id>.fader`, 받기는 `meter`. 카드의 **페이더 띠 밖을 누르면 `button` 부분**이 눌립니다(`button.mode`: `toggle`(기본) \| `momentary`. 켜지면 램프가 켜지고 `style.lampColor`) . 페이더 띠를 끌면 `fader` 부분이 움직입니다(`motion.touchMode`, 더블탭 초기화는 `fader`만). 미터는 장치가 보내는 값만 보여 줍니다(`receive`, 스크립트 없음). 아이콘 `style.icon`(`mic` 마이크가 기본, `none` 없음)과 `style.iconColor`. **아이콘 그림**: `style.iconImage`에 그림 파일(예: 패키지 옆 `icons/icon_00.png`)을 주면 위 아이콘 대신 그 그림이 나옵니다(비율 유지, `style.iconColor`를 정하면 그 색으로 물들임). 버튼의 아이콘에도 똑같이 쓸 수 있습니다. **모든 채널에 한꺼번에 적용되는 값**: Builder에서 채널 스트립 하나를 고르고 아래 값을 바꾸면 **패키지의 모든 채널 스트립**(모든 페이지)에 같은 값이 들어갑니다. 페이더의 Min·Max·Step, VU의 Min·Max·Step, VU 위치와 크기 `style.meterLeft`, `meterTop`(카드 왼쪽·위에서 %), `meterWidth`(가로 크기 %), `meterHeight`(세로 크기 %, 기본 7, 82, 86, 12). 이 목록은 위젯 종류의 `shared`에 있어서 다른 종류에도 쓸 수 있습니다. Default, 아이콘, 이름, 글자 등 그 밖의 값은 채널마다 따로입니다. **채널 이름과 아이콘**: `channelNo`(예: 그룹 변수 `$ch`)에 채널 고유 번호를 주면, 실행 중 **카드를 오른쪽 클릭**해 바꿉니다. **아이콘 위**를 누르면 그림 고르기 창(`iconFolder` 폴더의 그림들. 기본 `icons`)이 열려 고른 그림이 그 채널의 아이콘이 되고(`기본`은 원래대로), **그 밖**을 누르면 큰 글자 자리에 이름 입력칸이 열립니다(비우면 `style.text`). 둘 다 바로 `data/inputs.json`(`{"inputs": {"<번호>": {"name": "MIC 1", "icon": "icons/icon_03.png"}}}`)에 저장됩니다. 데모는 `icons/icon_00.png`~`icon_08.png`(마이크, 디스크, 라디오, 영상, 스피커, 귀, 리모트마이크, 불, 오실로스코프)가 있습니다. 페이더·VU 모양은 `fader_meter`와 같은 `style.color`, `capImage`, `capWidth`(캡 길이), `capHeight`(캡 두께), `trackColor`, `trackWidth`, `segments`, `yellowCount`, `redCount`, `segmentGap`, `lowColor`, `warnColor`, `peakColor`, `meterBackground`이고, 카드는 `style.background`, `style.radius`입니다 |
| `encoder` | Basic | 1×1 | 1×1, 2×2, 3×3 | min~max | `change`, `touch`, `release` | 1단 엔코더(팔레트 이름 "Encoder 1-layer"). 로터리 엔코더/노브. 끝이 있는 노브와 무한 회전 모두 (5.5) |
| `dual_encoder` | Basic | 2×2 | 1×1, 2×2, 3×3 | `outer`, `inner` 각각 min~max | 부분마다 `change`, `touch`, `release` | 2단 엔코더(팔레트 이름 "Encoder 2-layer"). 바깥 링과 안쪽 노브가 한 축에 있습니다(예: 바깥 = 주파수, 안쪽 = 게인). 아래 "여러 값을 가진 위젯" |
| `label` | Display | 2×1 | 아무 크기 | 텍스트 | — | 글자 표시. 수신으로 글자를 바꿀 수 있습니다. `style.align`: `center`(기본) \| `left` \| `right`. 왼쪽/오른쪽 정렬은 블록 가장자리에서 8px 안쪽에 맞춥니다. |
| `table` | Display | 8×4 | 아무 크기 | 고른 줄 번호(0 = 없음) | `press`, `change` | 목록 표(팔레트 이름 "List table"). 맨 위 한 칸은 머리글, 그 아래 한 칸마다 한 줄이라 `ch`칸 블록은 `ch - 1`줄을 보여 줍니다. **줄 하나가 항목 하나**이고 칸마다 버튼이 아닙니다: 줄 어디를 눌렀다 떼면 그 줄이 골라지고 값이 **목록 전체에서의 순번**(1부터, 화면 위치가 아님)이 되어 `$value`로 나갑니다. 보이는 줄보다 항목이 많으면 휠이나 위아래 끌기로 스크롤되고 오른쪽에 스크롤 막대가 나옵니다. 끌어서 스크롤한 터치는 줄을 고르지 않습니다. `maxItems`: 목록이 담는 최대 항목 수(기본 100. 타이머는 요일당 100개). 넘는 항목은 보이지 않습니다. `press`는 누를 때마다, `change`는 고른 줄이 바뀔 때 나갑니다. 머리글이나 항목이 없는 빈 줄은 눌러도 아무 일도 없습니다. `columns`: `"제목:폭"` 문자열 목록(폭은 블록 너비를 나누는 비율, 없으면 1). `items`: 줄마다 `"1\|이름\|09 : 00"`처럼 칸을 `\|`로 나눈 문자열. 스타일: `headerColor`(머리글 글자), `textColor`, `background`(줄 색), `color`(고른 줄 색), `colGap`(옆 칸 사이 간격 px), `rowGap`(줄 사이 간격 px). 둘 다 없으면 테마의 `tableColGap`, `tableRowGap`(기본 3), `radius`(칸 모서리 px, 기본 4), `fontSize`, `fontWeight`, `barColor`(스크롤 막대 색. 없으면 줄 글자색을 반투명으로 써서 줄 색과 상관없이 잘 보임, 끄는 동안 더 밝음), `cellAlign`(줄 글자 정렬 `center`(기본) \| `left` \| `right`. `left`면 글자 앞의 빈칸이 남아서 들여쓰기로 트리를 보일 수 있음). **칸 종류**: `"제목:폭:number"`는 줄의 순번(1, 2, 3 …)을 저절로 보이는 칸이고 `items`에 칸을 두지 않습니다. `"제목:폭:switch"`는 켜짐/꺼짐 칸으로 `items`의 값이 `1`(켜짐) 또는 `0`이고, 누르면 바뀝니다(줄은 골라지지 않음). 켜진 색은 `style.switchColor`(없으면 테마 `ok`). 폭이 `0`인 칸은 **보이지 않는 칸**이라 장치 코드 같은 값을 담습니다. `order`: `true`면 **줄을 끌어서 순서를 바꿉니다**(끄는 동안 그 줄이 손을 따라 자리를 옮기고, 놓으면 그 줄이 골라짐). 이때 위아래 끌기 스크롤은 하지 않고 휠과 스크롤 막대로만 스크롤합니다. `order`나 switch 칸이 있는 표는 바뀐 줄을 페이지를 옮겨도 기억하고, `store`를 주면 같은 저장 이름의 파일(`data/<store>.json`의 `rows`)에 순서와 스위치 값을 저장합니다. 다시 읽을 때는 **지금 패키지의 `items`에 맞춥니다**: 저장된 항목은 저장된 자리와 스위치 값을 지키고, 패키지에 새로 생긴 항목은 뒤에 붙고, 패키지에서 지운 항목은 빠집니다. 항목은 보이지 않는 칸 값(코드)으로 알아보므로 이름을 바꿔도 자리를 지킵니다(보이지 않는 칸이 없으면 switch가 아닌 칸 전체로 알아봄). 예: 일반설정 > 우선순위의 `gen_prio`(`순위:1:number`, `이벤트:4`, `Override:2:switch`, `Use:2:switch`, `code:0`, 항목 `키마이크\|1\|1\|KEY_` …). 항목을 더하거나 빼면 우선순위 개수가 바뀝니다. **계정 칸**: `"제목:폭:account_id"`, `"제목:폭:account_pw"`는 줄 N(1부터)이 **로그인 슬롯 N**의 아이디와 비밀번호를 현장 데이터(`data/accounts.json`)에서 보이는 칸이고 `items`에 칸을 두지 않습니다(비밀번호는 있으면 `••••••`). 실행 중 이 칸을 **두 번 누르면** 그 칸 위에 입력칸이 열립니다. 아이디는 지금 아이디로, 비밀번호는 빈칸(가려진 글자)으로 시작합니다. Enter를 누르면 규칙을 검사해 틀리면 이유를 알려 주고, 맞으면 "슬롯 N 의 아이디를 "…" (으)로 변경하시겠습니까?"를 묻고 **예**일 때만 저장합니다. Esc는 취소입니다. 규칙은 표의 속성에서 옵니다: `idMaxLength`(아이디 최대 글자 수, 기본 18), `pwMinLength`(비밀번호 최소 글자 수, 기본 4), `reservedIds`(쓸 수 없는 아이디, 줄마다 하나, 대소문자 무시). 그 밖에 아이디는 비거나 앞뒤 공백이 있거나 다른 슬롯과 같을 수 없고, 비밀번호는 앞뒤 공백이 있을 수 없습니다. 예: 일반설정 > 아이디/비밀번호의 `gen_acc`(`순번:1:number`, `권한:3`, `아이디:3:account_id`, `비밀번호:3:account_pw`, `설명:7`, 항목 `최고관리자\|전체기능에 대한 설정 및 운영` …). 항목 줄 수가 슬롯 수입니다. |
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
| (뱅크 범위) | 뱅크는 **블록이 있는 곳까지만** 보입니다. 첫 블록 앞의 빈 뱅크는 빠지고(버튼도 없음), `grid.cols`가 블록 끝보다 넓지 않으면 마지막 블록 뒤로도 넘어가지 않습니다. 예: GPI 영역(`grid.cols` 32, `bankNames` `"A,1,2,3,4"`)에서 온보드 반복을 0개로 하면 A가 빠지고 1, 2 …만, 슬롯 반복을 2뱅크로 하면 A, 1, 2만 보입니다. Builder에서 스크롤 영역을 고르면 안쪽 반복 영역마다 개수 칸 하나가 나옵니다(`countInBanks`인 반복은 뱅크 수, 아니면 복사 수). | |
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
| `count` | 복사본 수(템플릿 포함), 0~1024. **0이면 아무것도 보이지 않고 자리도 차지하지 않습니다**(템플릿은 남아 있어 다시 늘릴 수 있음). 예: 온보드 GPI 없음 | 4 |
| `countInBanks` | 켜면 스크롤 영역 설정에서 개수를 **뱅크 수**(across × down개씩)로 보여 주고 받습니다. 예: GPI 슬롯 반복은 2 → GPI 32개 | `false` |
| `countFrom` | 다른 위젯의 id(어느 페이지든). **보이는 복사 수가 그 위젯의 값을 따릅니다**: `countAdd` + `countScale` × 값. 단, `count`(디자인이 가진 복사 수)보다 많아지지 않고 0보다 적어지지 않습니다. 값은 그 위젯의 저장 값(`store` 파일), 없으면 `value.default`입니다. 실행 중(Play, Player)에만 따르고 Builder 편집 화면은 디자인 전체를 보여 줍니다. 스크롤 영역 안이면 페이지(뱅크)도 남은 복사까지만 생깁니다. 예: 스피커설정의 장치 반복 `spk_dev`(`countFrom` `gen_smx`) = 연결장비 > 스피커매트릭스 수만큼 장치(장치당 존 16개), 화재/매크로의 GPI 슬롯 `fire_gpis`(`countFrom` `gen_gpi`, `countScale` 16) = GPI16 카드 1장당 GPI 16개(0~4장, 디자인은 64개 = 뱅크 1~4), 리모트마이크의 ZONE 팔레트 `rm_zone`(`countFrom` `gen_smx`, `countScale` 16) | 없음 |
| `countScale` | `countFrom` 값 1당 복사 수 | `1` |
| `countAdd` | `countFrom`으로 정한 수에 더하는 복사 수(빼려면 음수) | `0` |

**선번장(`setup: map` 스크롤 영역)의 `countFrom`**: 반복과 같은 세 칸(`countFrom`, `countScale`, `countAdd`)을 선번장에 주면 **보이는 존 번호의 한도**가 됩니다. 한도를 넘는 존은 선번장에 그려지지 않고, 자동배열에서도 빠지며, 자리를 차지하지 않습니다. 놓아 둔 자리는 패키지에 그대로 남아서 값을 다시 올리면 돌아옵니다. 선번장의 페이지도 필요한 만큼만 생깁니다: 한도까지의 존을 자동배열로 놓을 만큼, 그리고 보이는 존이 놓인 페이지까지입니다(`grid.cols`보다 많아지지는 않음). 예: `spk_list`, `spk_list1`(`countFrom` `gen_smx`, `countScale` 16) = 스피커매트릭스 1대면 존 1~16만, 한 페이지.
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
| `buttonLook` | 버튼 모양: `2D`(평면, 기본) \| `3D`(입체: 그림자, 아래쪽 두께, 위가 밝고 아래가 어두운 면. 켜지면 눌려 들어간 모양) \| `check`(면 없이 왼쪽 체크박스 + 글자. 켜지면 `color`로 채워진 체크 표시. 한국어/영어 같은 선택 항목). Builder에서 아무것도 선택하지 않았을 때 Theme의 "Button look" |
| `gap`, `padding` | 그리드의 기본 칸 간격과 바깥 여백 (5.2) |
| `tableColGap`, `tableRowGap` | 목록 표(`table`)의 기본 칸 사이·줄 사이 간격(px, 기본 3). 표의 `style.colGap`/`style.rowGap`이 있으면 그것을 씁니다. Builder에서 아무것도 선택하지 않았을 때 Theme의 "Table gap, cells/rows" |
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
| `look` | button | `buttonLook` (`2D` \| `3D` \| `check`) |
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
- **기본 에셋**: Builder의 Assets 목록 맨 위에는 모든 프로젝트에 나오는 기본 에셋이 있습니다(`gui-builder/library/builtin_assets.json`, 지울 수 없음): `Speaker zones (spk_zone)` (64장치 × 16존 = 존 1–1024), `선번장 (spk_list)`, `Groups (spk_grp)`, `Timer list (timer_list)`(타이머 예약 목록 표: 열과 모양만, 내용 없음). 존 버튼이 든 에셋을 넣을 때 패키지에 `outputs`가 없으면 기본 8색을 함께 넣습니다.
- **목록 표의 내용은 넣지 않습니다**: `table`의 `items`(줄 내용)는 데이터이므로 에셋에 저장할 때 빠지고 `columns`와 스타일만 남습니다. 넣은 뒤의 내용은 나중에 만들어지는 데이터를 따릅니다.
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

### 5.12 현장 데이터 (`data` 폴더)

그룹·존 같은 것의 **이름과 파라미터는 패키지가 아니라 현장 데이터**에 둡니다. 같은 GUI 디자인(패키지)을 여러 현장에서 쓰고, 현장 데이터만 현장마다 다르며 장치와 주고받기 때문입니다. 모든 읽기·쓰기는 `GuiSiteData`(`shared/gui_core/gui_site_data.gd`)가 합니다.

- 위치: 패키지 파일 옆의 `data/` 폴더. 종류마다 JSON 파일 하나.
- 항목은 **번호(문자열)를 키**로 둡니다. 없는 번호는 그냥 없고, 항목에 파라미터를 더해도 옛 파일이 그대로 읽힙니다.
- 저장은 임시 파일에 쓴 뒤 바꿔치기해서, 저장 중에 꺼져도 파일이 깨지지 않습니다. `version`은 형식 버전입니다.

```json
// data/groups.json
{ "version": 1, "groups": { "1": { "name": "1층 로비" }, "3": { "name": "주차장" } } }
```

- **그룹 이름**: 스피커설정에서 그룹설정(`mode:group`)이 켜져 있을 때 그룹 버튼(`pick:group`)을 **오른쪽 클릭**하면 그 버튼 위에 바로 입력칸이 열립니다(따로 창이 뜨지 않음). Enter나 다른 곳 클릭이면 저장해서 바로 `groups.json`에 쓰고, Esc면 그대로 둡니다. 비우고 저장하면 이름이 지워집니다. 이름이 있는 그룹은 모든 페이지의 그룹 버튼에 그 이름이 보이고, 없으면 버튼 자체 글자(`GRP $grp`)가 보입니다. 그룹 기능(`setup`)이 없는 일반 버튼도 `"group": <그룹 번호>`를 주면 그 그룹의 이름을 보여 줍니다(이름이 없으면 자기 글자. 예: 타이머의 방송구역 GRP1~GRP24).

- **존 이름** (`data/zones.json`, `{"version": 1, "zones": {"3": {"name": "로비 천장"}}}`): 스피커설정 페이지에서 존 버튼(`setup: zone`, 선번장에 놓인 존 포함)을 **오른쪽 클릭**하면 어느 모드에서든 그 버튼 위에 입력칸이 열립니다. 저장·취소·지우기는 그룹 이름과 같습니다. 이름이 있는 존은 모든 페이지의 존 버튼과 리모트마이크의 ZONE 팔레트·슬롯에 그 이름이 보이고, 없으면 버튼 자체 글자(`ZONE $zone`)가 보입니다. 존의 다른 데이터(출력·그룹·선번장 자리)는 아직 패키지의 `zones`에 있습니다.

- **네트워크 연결** (TCP, `GuiNetwork`): 위젯 `net` 역할로 스크립트 없이 연결·해제·상태 표시를 만듭니다. 버튼 `net: "connect"`는 누르면 연결하고, 연결 중이거나 연결된 동안에는 `Disconnect`로 바뀌어 누르면 끊습니다(`netHost`: 주소가 든 글자 입력 버튼의 id, `netPort`: 포트가 든 숫자 입력 버튼의 id). 상태 표시는 `net: "status"`: 버튼(`displayOnly`, 예: `style.icon: "network"` 두 대의 컴퓨터 아이콘)은 연결되면 아이콘 색이 `netOnColor`(기본 노랑)로 바뀌고 끊기면 자기 `style.iconColor`로 돌아오며, 램프(led)는 연결되면 켜집니다. 실패하면 "연결에 실패했습니다."/"연결 시간이 초과되었습니다."(5초)/"연결이 끊어졌습니다." 창이 뜹니다. 연결은 페이지를 바꿔도 유지되고, 패키지를 열거나 Play를 시작하면 끊깁니다. 아직 보내거나 읽는 데이터는 없습니다. 예: 일반설정 네트워크 탭의 `gen_connect`, `gen_net_led`(`gen_ip`, `gen_port`).
- **로그인 계정** (`data/accounts.json`, `{"version": 1, "accounts": {"1": {"id": "kim", "pw": "pbkdf2$10000$<salt>$<hash>"}}}`): 슬롯 번호마다 아이디와 비밀번호. 비밀번호는 글자 그대로 두지 않고 **소금(salt)을 친 PBKDF2-HMAC-SHA256 해시**로만 둡니다. 그래서 파일을 열어 봐도 비밀번호를 알 수 없고, 화면에도 다시 보일 수 없습니다. 표의 `account_id`/`account_pw` 칸으로 바꿉니다(5.3 `table`). **로그인 창**: 버튼에 `loginSwitch: true`를 주면 그 버튼이 **로그인 스위치**가 됩니다(토글이나 체크 버튼. 예: 일반설정의 `로그인 사용` `gen_login_use`, `store: general`). 스위치가 켜져 있고 아이디와 비밀번호가 둘 다 있는 계정이 하나라도 있으면, Player에서 패키지를 열 때와 Builder의 Play를 시작할 때 **첫 페이지 위에 로그인 창**이 뜹니다. 맞는 아이디·비밀번호를 넣어야 닫히고(틀리면 "아이디 또는 비밀번호가 틀렸습니다."), `종료`는 Player를 끝내거나 Play 창을 닫습니다. 계정이 하나도 없으면 스위치가 켜져 있어도 묻지 않습니다(잠겨서 못 들어가는 일이 없도록). 들어온 슬롯 번호는 `GuiLogin.slot`에 남아, 나중에 권한별 메뉴 제한에 씁니다. **로그인 페이지 직접 디자인**: 레이아웃에 `login` 역할을 가진 위젯이 있는 페이지를 만들면, 기본 로그인 창 대신 **그 페이지가 로그인 화면**이 됩니다(`login: "submit"` 버튼이 있는 첫 페이지). 로그인이 필요한 동안에는 어느 페이지로 가려 해도 이 페이지가 나오고, 로그인하면 원래 가려던 페이지(없으면 이 페이지가 아닌 첫 페이지)로 갑니다. 역할: 버튼 `login: "id"`(글자 입력 `input: "text"`, 아이디), `login: "pw"`(글자 입력, 비밀번호. 점으로 보이고 입력칸도 가려짐. Enter를 누르면 바로 로그인 시도), `login: "submit"`(로그인 버튼); 라벨 `login: "message"`(틀린 이유. 평소에는 자기 글자), `login: "project"`(프로젝트 이름과 버전). 비밀번호는 시도할 때마다 지워지고 저장되지 않습니다. 종료 버튼은 `action: {"type": "quit"}`로 만듭니다. 위치·크기·색·배경·로고 이미지는 다른 페이지처럼 마음대로 꾸밉니다. 예: 데모의 `LOGIN` 페이지(`login_id`, `login_pw`, `login_ok`, `login_msg`, `login_project`, `login_quit`). 로그인 페이지가 없는 레이아웃은 기본 로그인 창을 씁니다. 스위치 값은 저장된 값(`data/<store>.json`), 없으면 `value.default`입니다.
- **출력 이름** (`data/outputs.json`, `{"version": 1, "outputs": {"1": {"name": "1층 앰프"}}}`): 스피커설정에서 출력설정(`mode:out`)이 켜져 있을 때 출력 버튼(`pick:out`, CH 1~32)을 **오른쪽 클릭**하면 그 버튼 위에 입력칸이 열립니다. 저장·취소·지우기는 그룹 이름과 같습니다. 이름이 있는 출력은 버튼에 그 이름이 보이고, 없으면 버튼 자체 글자(`OUT`)가 보입니다. 출력의 색은 아직 패키지의 `outputs`에 있습니다.

  그룹·존·출력 이름은 모두 **바꾸는 즉시 파일에 저장**되고, 프로그램을 다시 켜면 파일에서 읽어 그대로 보입니다.
- **타이머 목록** (`data/timers.json`): 요일(`sun` … `sat`)마다 예약 목록 하나, 요일당 최대 100개. 목록 순서가 순번(1부터)입니다.

```json
{ "version": 1, "timers": { "fri": [
  { "name": "방송예약이름", "start": "09:00", "end": "09:05", "func": "timer", "source": "bell-02.mp3", "groups": 3 }
] } }
```

| 키 | 설명 |
|---|---|
| `name` | 예약이름 |
| `start`, `end` | 예약시간, 예약종료 (`"HH:MM"`) |
| `func` | 사용기능 코드. `timer` → "타이머", `macro` → "매크로" (편집 칸의 사용 기능 버튼 값 0, 1과 같은 순서) |
| `source` | 음원/MACRO |
| `groups` | 방송할 그룹의 **32비트 마스크**. bit 0 = GRP 1 … bit 31 = GRP 32 (예: 3 = GRP 1, 2. `0x80800003` = GRP 1, 2, 24, 32). 그룹 **번호만** 저장하고, 목록의 지역설정 칸은 그릴 때마다 비트 연산으로 지금의 그룹 이름(`groups.json`, 없으면 `GRP n`)을 불러와 `,`로 잇습니다. 그래서 그룹 이름을 바꾸면 모든 예약의 지역설정이 따라 바뀝니다. |

- 목록 표(`table`)에 `"source": "timers"`를 주면 줄 내용을 `items` 대신 이 파일에서 읽습니다. 보여 주는 요일은 페이지에서 켜진 요일 버튼(`radio` + `weekday`)이고, 없으면 오늘입니다. 요일을 바꾸면 그 요일 목록이 나오고 맨 위부터, 고른 줄 없음(값 0)으로 시작합니다.
- **타이머 편집 (`timer` 역할)**: 버튼의 `timer` 키로 역할을 주면 스크립트 없이 함께 동작합니다(`GuiTimerEdit`).

| `timer` | 동작 |
|---|---|
| `name` | 글자가 예약이름 |
| `start_h`, `start_m`, `end_h`, `end_m` | 숫자 입력 버튼(`input: number`)의 값이 예약 시작·종료의 시·분 → `"HH:MM"`. 시작을 바꾸면 종료가 **5분 뒤**로 맞춰집니다. 자정은 넘기지 않아서 시작이 23:54보다 늦으면 종료는 0:00입니다(23:58 → 0:00). 그 뒤 종료는 직접 바꿀 수 있고, 목록에서 줄을 골라 채울 때는 저장된 종료가 그대로입니다. |
| `func` | `options` 버튼의 값이 사용기능 (0 = `timer`, 1 = `macro`) |
| `source` | 음원/MACRO. `options` 버튼이면 고른 항목(예: `Bell-01.mp3`, 고른 것 없음 = `""`), 아니면 글자(자기 글자 그대로면 `""`) |
| `group` | `group` 번호가 있는 토글. 켜진 것들이 32비트 그룹 마스크가 됩니다 |
| `add` | 추가하기: 위 칸들로 예약 하나를 만들어 **켜진 요일** 목록에 넣습니다. 목록 표는 새 줄이 보이게 스크롤하고 그 줄을 고릅니다. 그 요일이 이미 100개면 넣지 않습니다. |
| `edit` | 수정하기: 목록에서 고른 줄을 위 칸들의 값으로 바꿉니다. 고른 줄이 없으면 아무 일도 없습니다. |
| (정렬) | 추가하기·수정하기 뒤에는 그 요일 목록을 **예약시간(시작) 순, 같으면 예약종료 순**으로 정렬합니다(둘 다 같으면 원래 순서 유지). 순번은 정렬된 순서이고, 추가·수정한 예약은 정렬된 자리에서 골라진 채 보입니다. |
| `delete` | 개별삭제: 고른 줄만 지웁니다(뒤의 줄이 한 칸씩 올라옴). |
| `clear_day` | 요일삭제: 켜진 요일의 예약을 모두 지웁니다. |
| `clear_all` | 전체삭제: 모든 요일의 예약을 지웁니다. |
| `copy` | 요일복사: 버튼 아래에 일요일~토요일 목록이 펼쳐지고, 하나를 고르면 **켜진 요일의 예약이 그 요일로 복사**됩니다(그 요일에 있던 예약은 복사본으로 바뀜). 같은 요일을 고르면 아무 일도 없습니다. |
| `hol_month`, `hol_day` | 공휴일 편집 칸: 숫자 입력 버튼(월 1–12, 일 1–31) |
| `hol_add` | 공휴일 추가하기: 편집 칸 날짜를 공휴일 목록에 넣습니다. 날짜순으로 정렬되고, 이미 있는 날짜는 다시 넣지 않고 그 줄을 고릅니다. 없는 날짜(예: 4/31)는 넣지 않습니다(2/29는 됨). |
| `hol_delete` | 지우기: 공휴일 목록에서 고른 줄을 지웁니다. |
| `save` | 저장하기: 지금 타이머 전체를 `data/timers.json`에 씁니다. |
| `load` | 불러오기: `data/timers.json`을 다시 읽어 지금 상태를 바꿉니다. |

  공휴일 목록(`"source": "holidays"`인 표, 열: 순번, 날짜)에서 줄을 고르면 그 날짜가 `hol_month`, `hol_day` 칸에 들어갑니다. 공휴일은 `timers.json`의 `"holidays": ["01-01", "03-01", …]`(월-일, 날짜순, 최대 100개)에 타이머와 함께 저장되며, 저장하기·불러오기도 함께 적용됩니다. 전체삭제는 공휴일을 지우지 않습니다.

  타이머는 **파일 하나(`timers.json`)로 따로 관리**합니다. 추가·수정·삭제는 지금 상태(메모리)만 바꾸고 파일에는 **저장하기**를 눌러야 써집니다. 그래서 저장 전이면 불러오기로 마지막 저장 상태로 되돌릴 수 있습니다(예: 잘못 누른 전체삭제). 그룹 이름은 지금처럼 바로 저장됩니다.

  타이머 목록(`"source": "timers"`인 표)에서 줄을 고르면 그 예약의 값이 위 칸들에 들어갑니다: 예약이름, 시·분, 사용기능, 음원(목록에 없는 이름이면 고른 것 없음), 그리고 마스크의 비트가 켜진 그룹의 `group` 토글만 켜집니다.

- **페이지 설정 저장** (`data/<이름>.json`): 위젯에 `store`(저장 이름, 예: `"fire_macro"`)를 주면 같은 이름의 위젯들이 한 파일에 함께 저장됩니다. 위젯 id마다 값(`values`), 글자 입력 버튼의 글자(`texts`), `colorFrom` 버튼이 묶인 버튼 id(`engaged`)가 들어갑니다.

  ```json
  {"version": 1, "fire_macro": {"values": {"fire_gpi1": 1.0, "fire_flr1": 3.0},
    "texts": {}, "engaged": {"fire_gpi1": "fire_mode1"}}}
  ```

  같은 `store` 이름에 `storeAction`을 준 버튼이 저장·불러오기 버튼입니다(그 버튼 자신은 저장되지 않음). `save`는 지금 값을 파일에 쓰고, `load`는 파일을 다시 읽어 지금 상태를 바꿉니다. 프로그램을 켠 뒤 그 페이지가 처음 보일 때도 파일이 있으면 읽습니다. 그 저장 이름의 위젯 하나에라도 `storeAuto: true`가 있으면 **값이 바뀔 때마다 바로 저장**됩니다(저장하기를 누르지 않아도 됨). 이때 불러오기는 파일을 다시 읽는 용도입니다. 파일 이름에는 영문·숫자·`_`·`-`만 쓰이고 나머지 글자는 `_`가 됩니다. 화재/매크로 페이지는 유형·세부선택·언어·GPI·건물번호·층번호가 `fire_macro`이고, 저장하기(`fire_save`, `storeAuto` 켬)·불러오기(`fire_load`)가 그 버튼입니다. 그래서 편집하는 즉시 저장됩니다. 재난/화재/MACRO 탭 자체는 저장하지 않습니다.

- **매크로** (`data/macros.json`): 매크로 1~20, 매크로마다 제목과 동작(이벤트) 최대 20개. 장치가 순서대로 실행합니다.

  ```json
  {"version": 1, "macros": {"1": {"title": "M1", "events": [
    {"func": 19, "slot": 8, "port": 1, "set": 2, "velocity": 0, "data": "",
     "action": "SET BAUD, SLOT 8, PORT 1, 19200 BPS"}]}}}
  ```

  `func`는 장치의 기능 코드, `slot`·`port`·`set`·`velocity`는 칸 값(고르는 칸은 고른 순서 번호, 0부터), `data`는 글자 칸(IR 코드·SEND DATA), `action`은 목록에 보이는 글자입니다. 타이머처럼 추가·수정·삭제는 지금 상태만 바꾸고, **저장하기**를 눌러야 파일에 써집니다.

- **매크로 기능 목록** (`data/macro_funcs.json`): 매크로 편집에서 고를 수 있는 기능들입니다. 파일이 없으면 내장 목록(SAMA PA의 RELAY·MIXER·CHIME·PLAYER·TC04·DMX·MIDI·IR·DELAY·SPEAKER 기능 21개)을 씁니다. 파일이 있으면 내장 목록을 **통째로 바꾸므로** 현장마다 기능을 더하고, 바꾸고, 뺄 수 있습니다.

  ```json
  {"version": 1, "macro_funcs": {"list": [
    {"code": 19, "name": "SET BAUD", "menu": "TC04 › SET BAUD",
     "slot": {"label": "SLOT NO", "min": 0, "max": 99, "default": 1},
     "port": {"label": "PORT NO", "min": 0, "max": 99, "default": 1},
     "set":  {"label": "BAUD RATE", "options": ["4800 BPS", "9600 BPS", "19200 BPS"]},
     "action": "SET BAUD, SLOT {slot}, PORT {port}, {set}"}]}}
  ```

  | 키 | 설명 |
  |---|---|
  | `code` | 장치의 기능 코드(이벤트의 `func`) |
  | `name` | FUNCTION 버튼에 보이는 이름 |
  | `menu` | 기능 목록에서의 자리. `›`(또는 `>`)로 나누면 **분류**가 됩니다: `"RELAY › GPO16"` = RELAY 분류 안의 GPO16, `"MIXER › INPUT › Volume"` = 두 단계. 나눔이 없으면(`"CHIME"`) 분류 없이 바로 기능입니다. 분류와 기능은 목록에 처음 나오는 순서대로 보입니다 |
  | `slot`, `port`, `set`, `velocity` | 이 기능의 칸. **빠진 칸은 쓰지 않는 칸이라 숨습니다.** 각 칸의 `label`(SLOT NO, CH NO …)이 칸 이름 라벨에 보이고, 칸 종류는 셋 중 하나: 숫자(`min`, `max`, `default`), 고르기(`"options": [...]`, 또는 `"options": "@groups"` = 스피커 그룹 이름 GRP 1~32), 글자(`"text": true`, 이벤트의 `data`로 저장) |
  | `action` | 목록 글자. `{slot}` `{port}` `{set}` `{velocity}` `{data}`에 칸 값이 들어갑니다(고르기 칸은 고른 글자) |

- **매크로 편집 (`macro` 역할)**: 위젯의 `macro` 키로 역할을 주면 스크립트 없이 함께 동작합니다(`GuiMacroEdit`).

| `macro` | 위젯 | 동작 |
|---|---|---|
| `pick` | 버튼(같은 `radio`) | 페이지 순서로 N번째 버튼이 매크로 N을 고릅니다(켜진 것 없음 = 1). 반복(repeat)으로 20개를 만들면 됩니다 |
| `title` | 글자 입력 버튼 | 고른 매크로의 TITLE |
| `funcs` | 표(`"source": "macro_funcs"`) | 기능 목록. `menu`의 분류로 **접히는 트리**입니다: 처음엔 분류가 모두 닫혀 있고(`▶ RELAY`), 분류 줄을 누르면 열리고(`▼ RELAY`, 안의 기능이 들여쓰기되어 아래에 나옴) 다시 누르면 닫힙니다. 기능 줄을 고르면 FUNCTION과 칸들이 그 기능으로 바뀌고 칸 값은 기본값이 됩니다. 고른 기능의 줄이 켜져 보입니다. 그 기능의 분류가 닫혀 있으면 **분류 줄이 대신 켜지고**(두 단계면 보이는 가장 깊은 분류), 분류를 열면 기능 줄이 켜집니다(예: 동작 목록에서 GPO BUILT-IN 줄을 고르면 닫힌 `▶ RELAY`가 켜지고, RELAY를 열면 `GPO BUILT IN`이 켜짐). 열린 분류는 페이지를 옮겨도 남습니다. 들여쓰기가 보이려면 표의 `style.cellAlign`을 `left`로 둡니다 |
| `func` | 버튼 | 지금 기능의 이름. 누르면 기능 목록이 펼쳐져 여기서도 고를 수 있습니다. 보여 주기만 하려면 `displayOnly: true`(화재/매크로 페이지의 FUNCTION이 이렇게 되어 있음) |
| `slot`, `port`, `set`, `velocity` | 버튼 | 기능의 칸. 기능에 따라 숫자 입력·고르기(`optionsPick: list`면 목록)·글자 입력으로 **바뀌고**, 기능이 쓰지 않으면 숨습니다 |
| `slot_cap`, `port_cap`, `set_cap`, `velocity_cap` | 라벨 | 칸 이름(기능의 `label`). 칸과 함께 숨습니다 |
| `list` | 표(`"source": "macro_events"`) | 고른 매크로의 동작 목록(열: 순번, ACTION). 줄을 고르면 그 동작이 FUNCTION과 칸들에 들어갑니다 |
| `add` | 버튼 | 추가하기: 칸들의 동작을 맨 뒤에 넣습니다(20개면 넣지 않음) |
| `insert` | 버튼 | 끼워넣기: 고른 줄 앞에 넣습니다 |
| `edit` | 버튼 | 수정하기: 고른 줄을 칸들의 동작으로 바꿉니다 |
| `delete` | 버튼 | 삭제하기: 고른 줄을 지웁니다 |
| `clear` | 버튼 | 전체삭제: 고른 매크로의 동작과 제목을 지웁니다 |
| `save` | 버튼 | 저장하기: 매크로 전체를 `data/macros.json`에 씁니다. 이 버튼에 `storeAuto: true`를 주면 **바뀔 때마다 바로 저장**됩니다(추가·끼워넣기·수정·삭제·전체삭제·TITLE). 화재/매크로 페이지의 `fire_m_save`가 이렇게 되어 있습니다 |
| `load` | 버튼 | 불러오기: 파일을 다시 읽어 지금 상태를 바꿉니다. 프로그램을 켜고 매크로가 처음 보일 때도 파일을 읽으므로 저장한 매크로가 그대로 돌아옵니다 |

  고른 기능은 페이지를 옮겨도 남습니다. 화재/매크로 페이지의 매크로 편집(`fire_m_…`)은 모두 `showWith: fire_mode2`라서 MACRO 설정일 때만 보입니다. MACRO 설정에서 GPI 아래 두 줄(ON / Off)은 그 GPI가 켜질 때·꺼질 때 실행할 매크로 번호입니다.

- **리모트 마이크** (`data/remotes.json`): 리모트 A, B, 1~4. 리모트마다 4페이지 × 15버튼(`slots`, 60개, 페이지 순)과 슬립 시간(`sleep`, 분, 0 = 없음).

  ```json
  {"version": 1, "remotes": {"A": {"slots": [1001, 2003, 0, …], "sleep": 10}}}
  ```

  버튼 값은 종류 + 번호입니다: 그룹 1000+N, 존 2000+N, 기능 3000+N(1 CONNECT, 2 VOL UP, 3 VOL DOWN, 4 MP3, 5 EXT IN, 6 PREV, 7 NEXT, 8 VU), 매크로 4000+N. 0은 빈 버튼입니다.

- **리모트 편집 (`remote` 역할)**: 위젯의 `remote` 키로 역할을 주면 스크립트 없이 함께 동작합니다(`GuiRemoteEdit`). 리모트에 버튼을 넣는 것은 **끌어다 놓기**입니다.

| `remote` | 위젯 | 동작 |
|---|---|---|
| `item` | 버튼 | 팔레트 버튼. `remoteItem`이 넣을 것: `"group:3"`, `"zone:12"`, `"func:1"`~`"func:8"`, `"macro:5"`. 반복 안에서는 `"group:$grp"`처럼 $파라미터를 씁니다. 그룹 버튼은 그룹 이름, 존 버튼은 존 이름(있을 때), 매크로 버튼은 매크로 제목을 보여 줍니다. 리모트마이크 페이지의 FUNCTION 8개는 아이콘 버튼입니다(`connect`, `vol_up`, `vol_down`, `mp3`, `input`, `file_prev`, `file_next`, `vu`). 슬롯에 놓으면 슬롯도 그 아이콘으로 보입니다. 빈 슬롯에 끌어다 놓으면 그 슬롯에 들어갑니다 |
| `slot` | 버튼 | 리모트의 버튼. 페이지 순서로 N번째가 슬롯 N(15개). 들어 있는 슬롯은 그 팔레트 버튼의 모양(색·글자)으로 보이고, 빈 슬롯은 자기 모양입니다. 빈 슬롯에 놓으면 **옮겨지고**, 슬롯 밖에 놓으면 **빠집니다**. 들어 있는 슬롯에는 놓이지 않습니다 |
| `id_prev`, `id_next` | 버튼 | ▼ ▲ 앞/다음 리모트(A, B, 1~4) |
| `id_name` | 라벨 | 리모트 이름 |
| `page_prev`, `page_next` | 버튼 | ◀ ▶ 리모트의 앞/다음 페이지(1~4) |
| `page_name` | 라벨 | 페이지 번호 |
| `sleep` | 고르기 버튼(`options`) | 슬립 시간. 고른 글자의 숫자가 분입니다(`"10분"` = 10, `"없음"` = 0) |
| `save` | 버튼 | 저장하기: `data/remotes.json`에 씁니다. `storeAuto: true`면 바뀔 때마다 바로 저장됩니다(리모트마이크 페이지의 `rm_save`) |
| `load` | 버튼 | 불러오기: 파일을 다시 읽습니다 |

  보고 있는 리모트와 페이지는 페이지를 옮겨도 남습니다.

- 아직 존·출력은 패키지(`zones`, `outputs`)에 있습니다. 뒤따라 옮깁니다.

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

**`net` 규칙 (구현됨).** TCP로 오는 프레임(`STX … ETX`)을 위젯 값에 연결합니다. 프레임 전체를 보내기(`net` 스크립트 명령)와 같은 모양으로 적습니다. STX/ETX도 규칙에 직접 넣습니다.

```json
"receive": [
  { "net": "\\x02VU_I{$ch:03}{$value:03}\\x03", "inMin": 0, "inMax": 9 },
  { "net": "\\x02VU_I000{$value:1*}\\x03",      "inMin": 0, "inMax": 9 }
]
```

| 표기 | 뜻 |
|---|---|
| `\xHH` | 바이트 HH (`\x02` STX, `\x03` ETX). `\\`는 역슬래시 |
| `{$ch:03}` | 정확히 3자리 숫자. 위젯의 그룹 변수 `$ch`(채널 스트립은 `channelNo`)와 같아야 맞습니다. 다른 변수 이름도 됩니다. 자리 수를 생략하면 숫자 덩어리입니다. |
| `{$value:03}` | 값이 되는 숫자 (규칙마다 정확히 하나) |
| `{$value:1*}` | 채널마다 1자리씩 이어진 값 (1번 채널부터). 위젯은 자기 `$ch` 번째 자리를 씁니다. 위 둘째 규칙은 `VU_I000` 한 프레임으로 32채널을 모두 바꿉니다. |
| 그 밖의 글자 | 프레임에 그대로 있어야 합니다 |
| `inMin`, `inMax` | (둘 다 있을 때) 장치가 세는 범위. 위젯의 `min~max`로 늘려 씁니다. 없으면 숫자를 그대로 쓰고 `min~max`로 자릅니다. |

프로토콜: `STX + 명령(4글자) + 채널(3자리) + 값 + ETX`. 앞 8바이트(STX+명령+채널)가 같은 프레임은 마지막 것만 기억해 두었다가, 페이지를 다시 열면 바로 적용합니다. 새 VU 미터(`channel`, `fader_meter`)는 위 두 규칙(`VU_I`)을 기본으로 가지고, OUTPUT 페이지는 `VU_O`로 바꿔 적습니다. Builder에서는 위젯(또는 부분)의 Receive 칸에서 규칙을 고치고, 시험 프레임을 넣어 어느 규칙에 맞는지 볼 수 있습니다. 채널 스트립의 `meter.receive`는 모든 채널 스트립에 같이 적용됩니다.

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
