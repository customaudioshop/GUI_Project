class_name GuiWidgetTypes
extends RefCounted
## Every widget type the Builder offers and the Player draws, in one table.
##
## A type's entry says everything the rest of the app needs to know about it:
## where it sits in the palette, which block sizes it comes in, which events
## it fires, which properties the inspector shows and what a new one holds.
## Adding a widget type starts here; the palette and the inspector follow.
##
## Sizes are in grid cells (docs/Package-format.md 5.2). A type with "sizes"
## only comes in those sizes on a page or in a panel; inside a group (a
## component) every widget may take any size. A type without "sizes" may take
## any size anywhere.
##
## "presets" lists the sizes the palette offers ready-made, each as its own
## item named with its size. Without it the palette offers one item, at the
## default "size", named just by the type.
##
## "variants" are extra palette items: the same type with some fields preset,
## e.g. arrow buttons. Each has a "name", a "size", the fields to "set" on the
## new widget and an "id" base for its ids (arrow_up1, arrow_up2 …).
##
## "parts" names the values of a widget that has more than one, e.g. a dual
## encoder's "outer" and "inner". Each part keeps its own "value", "motion",
## "on" and "receive" under its name; its events go out as "<id>.<part>".
##
## "layer": "back" marks background types: they ignore the no-overlap rule,
## are drawn behind every other block in the same container and do not take
## clicks on the canvas (pick them in the hierarchy). With "area": "full"
## they cover the whole page or panel whatever their cells say.
##
## "container" marks types that hold other widgets in "children":
##   "strict"  children keep to their types' sizes (panel)
##   "free"    children take any size (group, i.e. a component's inside)
##
## A "scroll" area is a strict container with more columns than it shows
## (grid "cols"), moved sideways by its arrows and bank buttons, a swipe or the
## mouse wheel.
##
## A "repeat" area holds one block (its template) and shows "count" numbered
## copies of it; see GuiPackage.refresh_repeats.

const CATEGORIES: Array = [
	["basic", "Basic"],
	["display", "Display"],
	["structure", "Structure"],
]

const _VALUE_01 := {"min": 0, "max": 1, "step": 0, "default": 0}
## The receive rules a new VU meter starts with (GuiReceive): input levels 0-9
## of one channel, and of all channels at once (channel "000").
const _VU_IN_RULES := [
	{"net": "\\x02VU_I{$ch:03}{$value:03}\\x03", "inMin": 0, "inMax": 9},
	{"net": "\\x02VU_I000{$value:1*}\\x03", "inMin": 0, "inMax": 9},
]
## A fader's range in the palette: 0 … 100.
const _VALUE_FADER := {"min": 0, "max": 100, "step": 0, "default": 0}

const TYPES := {
	"button": {
		"name": "Button", "category": "basic",
		# One palette item at 1x1; resize it to anything up to 4x4, one cell at a time.
		"size": [1, 1],
		"sizes": [[1, 1], [2, 1], [3, 1], [4, 1], [1, 2], [2, 2], [3, 2], [4, 2],
			[1, 3], [2, 3], [3, 3], [4, 3], [1, 4], [2, 4], [3, 4], [4, 4]],
		"variants": [
			{"name": "Arrow ↑", "size": [1, 1], "id": "arrow_up", "set": {"style": {"icon": "up", "text": ""}}},
			{"name": "Arrow ↓", "size": [1, 1], "id": "arrow_down", "set": {"style": {"icon": "down", "text": ""}}},
			{"name": "Arrow ←", "size": [1, 1], "id": "arrow_left", "set": {"style": {"icon": "left", "text": ""}}},
			{"name": "Arrow →", "size": [1, 1], "id": "arrow_right", "set": {"style": {"icon": "right", "text": ""}}},
			{"name": "Stop ■", "size": [1, 1], "id": "stop", "set": {"style": {"icon": "stop", "text": ""}}},
			{"name": "Pause ❚❚", "size": [1, 1], "id": "pause", "set": {"style": {"icon": "pause", "text": ""}}},
			{"name": "Record ●", "size": [1, 1], "id": "record", "set": {"style": {"icon": "record", "text": "", "iconColor": "#E53935"}}},
			{"name": "Rewind ◀◀", "size": [1, 1], "id": "rewind", "set": {"style": {"icon": "rewind", "text": ""}}},
			{"name": "Fast fwd ▶▶", "size": [1, 1], "id": "ffwd", "set": {"style": {"icon": "ffwd", "text": ""}}},
			{"name": "Prev track ⏮", "size": [1, 1], "id": "prev", "set": {"style": {"icon": "prev", "text": ""}}},
			{"name": "Next track ⏭", "size": [1, 1], "id": "next", "set": {"style": {"icon": "next", "text": ""}}},
		],
		"events": ["press", "release", "change"],
		"props": [
			{"key": "style.text", "label": "Text", "kind": "text"},
			{"key": "shareKey", "label": "Share name: buttons with the same name share their send scripts (e.g. preset, group)", "kind": "text"},
			{"key": "style.fontSize", "label": "Font size", "kind": "int", "min": 6, "max": 200, "theme": "fontSize"},
			{"key": "style.fontWeight", "label": "Font weight", "kind": "choice", "options": ["normal", "bold", "light"], "theme": "fontWeight"},
			{"key": "style.textColor", "label": "Text color", "kind": "color", "theme": "text"},
			{"key": "style.badge", "label": "Corner text (e.g. $zone)", "kind": "text"},
			{"key": "style.icon", "label": "Icon", "kind": "choice", "options": ["none", "up", "down", "left", "right", "stop", "pause", "record", "rewind", "ffwd", "prev", "next", "connect", "vol_up", "vol_down", "mp3", "input", "file_prev", "file_next", "vu", "network", "mic"]},
			{"key": "style.iconColor", "label": "Icon color", "kind": "color", "theme": "text"},
			{"key": "style.iconImage", "label": "Icon picture (a picture file, e.g. from the icons folder; over the icon above)", "kind": "image"},
			{"key": "style.textOutline", "label": "Outline (px)", "kind": "int", "min": 0, "max": 20, "theme": "textOutline"},
			{"key": "style.textOutlineColor", "label": "Outline color", "kind": "color", "theme": "textOutlineColor"},
			{"key": "style.textShadow", "label": "Shadow (px)", "kind": "int", "min": 0, "max": 20, "theme": "textShadow"},
			{"key": "style.textShadowColor", "label": "Shadow color", "kind": "color", "theme": "textShadowColor"},
			{"key": "style.textShadowBlur", "label": "Shadow blur (px)", "kind": "int", "min": 0, "max": 20, "theme": "textShadowBlur"},
			{"key": "mode", "label": "Mode", "kind": "choice", "options": ["momentary", "toggle"]},
			{"key": "radio", "label": "One-of group (same name: only one on)", "kind": "text"},
			{"key": "colorFrom", "label": "Engage to one-of group (lit: colour of the group's button on when pressed)", "kind": "text"},
			{"key": "showWith", "label": "Show only while these buttons are lit (ids, comma separated)", "kind": "text"},
			{"key": "textWhen", "label": "Text while a button is lit, one per line (id: text)", "kind": "lines"},
			{"key": "hideWith", "label": "Hide while these buttons are all lit (ids, comma separated)", "kind": "text"},
			{"key": "showEngaged", "label": "Show only while button (id) belongs to its group's lit button", "kind": "text"},
			{"key": "group", "label": "Speaker group no. (shows its name, 0 = none)", "kind": "int", "min": 0, "max": 1024},
			{"key": "timer", "label": "Timer editor role", "kind": "choice", "options": ["none", "name", "start_h", "start_m", "end_h", "end_m", "func", "source", "group", "add", "edit", "delete", "clear_day", "clear_all", "copy", "save", "load", "hol_month", "hol_day", "hol_add", "hol_delete"]},
			{"key": "displayOnly", "label": "Display only (touch does nothing)", "kind": "bool"},
			{"key": "remote", "label": "Remote editor role", "kind": "choice", "options": ["none", "item", "slot", "id_prev", "id_next", "id_name", "page_prev", "page_next", "page_name", "sleep", "save", "load"]},
			{"key": "remoteItem", "label": "Remote item (group:N, zone:N, func:N, macro:N; $params work)", "kind": "text"},
			{"key": "macro", "label": "Macro editor role", "kind": "choice", "options": ["none", "pick", "title", "func", "slot", "port", "set", "velocity", "add", "insert", "edit", "delete", "clear", "save", "load"]},
			{"key": "options", "label": "Options, one per line (each press shows the next)", "kind": "lines"},
			{"key": "optionsPick", "label": "Options: step on each press, or pick from a list", "kind": "choice", "options": ["step", "list"]},
			{"key": "input", "label": "Typed input (number: value.min-max, text: shown on it)", "kind": "choice", "options": ["none", "number", "text"]},
			{"key": "inputPattern", "label": "Text input must match (regular expression, e.g. an IP address)", "kind": "text"},
			{"key": "loginSwitch", "label": "Login switch: when on (toggle), the app asks for a login at start", "kind": "bool"},
			{"key": "login", "label": "Login page role (id / pw: text inputs; submit: logs in)", "kind": "choice", "options": ["none", "id", "pw", "submit"]},
			{"key": "net", "label": "Network role (connect: connects / disconnects over TCP; status: icon lights while connected)", "kind": "choice", "options": ["none", "connect", "status"]},
			{"key": "netOnColor", "label": "Network status: icon color while connected (off: the icon color)", "kind": "color", "theme": "warning"},
			{"key": "netHost", "label": "Network connect: id of the text input with the address", "kind": "text"},
			{"key": "netPort", "label": "Network connect: id of the number input with the port", "kind": "text"},
			{"key": "netAuto", "label": "Network connect: connect by itself at start (after the login) with the saved address and port", "kind": "bool"},
			{"key": "netAutoWith", "label": "Network connect: id of a check button; connects at start only while it is on", "kind": "text"},
			{"key": "value.min", "label": "Value min", "kind": "int", "min": -100000, "max": 100000},
			{"key": "value.max", "label": "Value max", "kind": "int", "min": -100000, "max": 100000},
			{"key": "value.default", "label": "Value at start", "kind": "int", "min": -100000, "max": 100000},
			{"key": "store", "label": "Stored as (name: saved in data/<name>.json)", "kind": "text"},
			{"key": "storeAction", "label": "Store button: save or load its store", "kind": "choice", "options": ["none", "save", "load"]},
			{"key": "storeAuto", "label": "Saves on every change (store, or a macro save button)", "kind": "bool"},
			{"key": "weekday", "label": "On at start on this weekday", "kind": "choice", "options": ["none", "sun", "mon", "tue", "wed", "thu", "fri", "sat"]},
			{"key": "setup", "label": "Speaker setup role", "kind": "choice", "options": ["none", "mode:out", "mode:group", "mode:area", "mode:info", "pick:out", "pick:group", "zone", "arrange", "clear"]},
			{"key": "style.look", "label": "Look", "kind": "choice", "options": ["2D", "3D", "check"], "theme": "buttonLook"},
			{"key": "style.color", "label": "Color", "kind": "color", "theme": "primary"},
			{"key": "style.background", "label": "Face color (off)", "kind": "color", "theme": "surface"},
		],
		"defaults": {"mode": "momentary", "style": {"text": "Button"},
			"value": {"min": 0, "max": 1, "step": 1, "default": 0},
			"on": {}, "receive": []},
	},
	"fader": {
		"name": "Fader", "category": "basic",
		"size": [1, 3], "sizes": [[1, 2], [1, 3], [1, 4], [1, 5], [2, 8], [2, 1], [3, 1], [4, 1], [8, 2]],
		"events": ["change", "touch", "release"],
		"props": [
			{"key": "motion.touchMode", "label": "Touch mode", "kind": "choice", "options": ["relative", "jump"]},
			{"key": "style.color", "label": "Fill color", "kind": "color", "theme": "primary"},
			{"key": "style.background", "label": "Background color", "kind": "color", "theme": "surface"},
			{"key": "style.capImage", "label": "Cap image", "kind": "image"},
			{"key": "style.capWidth", "label": "Cap width (px, 0 = auto)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.capHeight", "label": "Cap height (px, 0 = auto)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.trackColor", "label": "Guide line color", "kind": "color", "theme": "border"},
			{"key": "style.trackWidth", "label": "Guide line width (px)", "kind": "int", "min": 0, "max": 100},
			{"key": "style.trackTop", "label": "Guide line top (px)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.trackBottom", "label": "Guide line bottom (px)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.travelTop", "label": "Cap top limit (px)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.travelBottom", "label": "Cap bottom limit (px)", "kind": "int", "min": 0, "max": 2000},
		],
		"defaults": {"value": _VALUE_FADER,
			"style": {"background": "#202226", "trackWidth": 4, "trackTop": 8, "trackBottom": 8, "travelTop": 0, "travelBottom": 0},
			"motion": {"touchMode": "relative", "sensitivity": 1.0,
				"resetOnDoubleTap": true, "sendInterval": 20},
			"on": {}, "receive": []},
	},
	"fader_meter": {
		"name": "Fader + VU", "category": "basic",
		"size": [2, 8], "sizes": [[2, 4], [2, 5], [2, 6], [2, 7], [2, 8]],
		"parts": ["fader", "meter"],
		"events": ["change", "touch", "release"],
		"props": [
			{"key": "fader.label", "label": "Fader name", "kind": "text"},
			{"key": "meter.label", "label": "Meter name", "kind": "text"},
			{"key": "motion.touchMode", "label": "Touch mode", "kind": "choice", "options": ["relative", "jump"]},
			{"key": "style.color", "label": "Fill color", "kind": "color", "theme": "primary"},
			{"key": "style.background", "label": "Background color", "kind": "color", "theme": "surface"},
			{"key": "style.capImage", "label": "Cap image", "kind": "image"},
			{"key": "style.capWidth", "label": "Cap width (px, 0 = auto)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.capHeight", "label": "Cap height (px, 0 = auto)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.trackColor", "label": "Guide line color", "kind": "color", "theme": "border"},
			{"key": "style.trackWidth", "label": "Guide line width (px)", "kind": "int", "min": 0, "max": 100},
			{"key": "style.trackTop", "label": "Guide line top (px)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.trackBottom", "label": "Guide line bottom (px)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.travelTop", "label": "Cap top limit (px)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.travelBottom", "label": "Cap bottom limit (px)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.meterTop", "label": "VU top (px)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.meterBottom", "label": "VU bottom (px)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.meterWidth", "label": "VU width (px, 0 = auto)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.meterRight", "label": "VU right margin (px)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.meterBackground", "label": "VU background", "kind": "color", "theme": "background"},
			{"key": "style.segmentGap", "label": "Segment gap (px)", "kind": "int", "min": 0, "max": 40},
			{"key": "style.segments", "label": "Segments", "kind": "int", "min": 2, "max": 60},
			{"key": "style.yellowCount", "label": "Yellow segments", "kind": "int", "min": 0, "max": 60},
			{"key": "style.redCount", "label": "Red segments", "kind": "int", "min": 0, "max": 60},
			{"key": "style.lowColor", "label": "Low color", "kind": "color", "theme": "ok"},
			{"key": "style.warnColor", "label": "Mid color", "kind": "color", "theme": "warning"},
			{"key": "style.peakColor", "label": "High color", "kind": "color", "theme": "danger"},
		],
		"defaults": {
			"motion": {"touchMode": "relative", "sensitivity": 1.0,
				"resetOnDoubleTap": true, "sendInterval": 20},
			"style": {"segments": 16, "yellowCount": 3, "redCount": 1, "meterBackground": "#101113",
				"background": "#202226", "trackWidth": 4, "trackTop": 8, "trackBottom": 8, "travelTop": 0, "travelBottom": 0,
				"meterTop": 0, "meterBottom": 0, "meterWidth": 0, "meterRight": 0,
				"segmentGap": 2},
			"fader": {"label": "Level", "value": _VALUE_FADER, "on": {}, "receive": []},
			# The meter only shows what the device sends: no scripts.
			"meter": {"label": "VU", "value": _VALUE_01, "receive": _VU_IN_RULES},
		},
	},
	"channel": {
		"name": "Channel strip", "category": "basic",
		"size": [4, 2], "sizes": [[3, 2], [4, 2], [5, 2], [4, 3], [6, 3]],
		"parts": ["button", "fader", "meter"],
		# Set once for every channel strip: editing one of these in the Builder
		# changes it on all widgets of the type (icon and name are per channel).
		"shared": ["fader.value.min", "fader.value.max", "fader.value.step",
			"meter.value.min", "meter.value.max", "meter.value.step", "meter.receive",
			"style.meterLeft", "style.meterTop", "style.meterWidth", "style.meterHeight",
			"button.on.press", "button.on.release", "button.on.change", "button.on.touch",
			"fader.on.press", "fader.on.release", "fader.on.change", "fader.on.touch",
			"button.receive", "fader.receive"],
		"events": ["press", "release", "change", "touch"],
		"props": [
			{"key": "style.text", "label": "Big text (e.g. IN)", "kind": "text"},
			{"key": "style.caption", "label": "Caption at the top right (e.g. INPUT)", "kind": "text"},
			{"key": "channelNo", "label": "Channel no. (e.g. $ch of its group). Its name, set with a right click while running, replaces the big text (data/inputs.json)", "kind": "text"},
			{"key": "style.icon", "label": "Icon", "kind": "choice", "options": ["none", "mic", "connect", "vol_up", "vol_down", "mp3", "input", "network"]},
			{"key": "style.iconImage", "label": "Icon picture (from the icons folder; over the icon above)", "kind": "image"},
			{"key": "iconFolder", "label": "Folder of the pictures a right click on the icon offers (default icons)", "kind": "text"},
			{"key": "style.iconColor", "label": "Icon color", "kind": "color", "theme": "text"},
			{"key": "style.lampColor", "label": "Lamp color (lit while the button is on)", "kind": "color", "theme": "ok"},
			{"key": "button.mode", "label": "Button (card) mode", "kind": "choice", "options": ["toggle", "momentary"]},
			{"key": "motion.touchMode", "label": "Fader touch mode", "kind": "choice", "options": ["relative", "jump"]},
			{"key": "style.color", "label": "Fader fill color", "kind": "color", "theme": "primary"},
			{"key": "style.background", "label": "Card color", "kind": "color", "theme": "surface"},
			{"key": "style.capImage", "label": "Fader cap image", "kind": "image"},
			{"key": "style.capWidth", "label": "Cap length (px, 0 = auto)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.capHeight", "label": "Cap thickness (px, 0 = auto)", "kind": "int", "min": 0, "max": 2000},
			{"key": "style.trackColor", "label": "Guide line color", "kind": "color", "theme": "border"},
			{"key": "style.trackWidth", "label": "Guide line width (px)", "kind": "int", "min": 0, "max": 100},
			{"key": "style.meterLeft", "label": "VU left (% of the card)", "kind": "int", "min": 0, "max": 100},
			{"key": "style.meterTop", "label": "VU top (% of the card)", "kind": "int", "min": 0, "max": 100},
			{"key": "style.meterWidth", "label": "VU width, horizontal size (% of the card)", "kind": "int", "min": 1, "max": 100},
			{"key": "style.meterHeight", "label": "VU height, vertical size (% of the card)", "kind": "int", "min": 1, "max": 100},
			{"key": "style.meterBackground", "label": "VU background", "kind": "color", "theme": "background"},
			{"key": "style.segmentGap", "label": "Segment gap (px)", "kind": "int", "min": 0, "max": 40},
			{"key": "style.segments", "label": "Segments", "kind": "int", "min": 2, "max": 60},
			{"key": "style.yellowCount", "label": "Yellow segments", "kind": "int", "min": 0, "max": 60},
			{"key": "style.redCount", "label": "Red segments", "kind": "int", "min": 0, "max": 60},
			{"key": "style.lowColor", "label": "Low color", "kind": "color", "theme": "ok"},
			{"key": "style.warnColor", "label": "Mid color", "kind": "color", "theme": "warning"},
			{"key": "style.peakColor", "label": "High color", "kind": "color", "theme": "danger"},
		],
		"defaults": {
			"motion": {"touchMode": "relative", "sensitivity": 1.0,
				"resetOnDoubleTap": true, "sendInterval": 20},
			"style": {"icon": "mic", "text": "IN", "caption": "INPUT", "segments": 12, "yellowCount": 2,
				"redCount": 1, "meterBackground": "#101113", "background": "#2A2C30", "radius": 10,
				"meterLeft": 7, "meterTop": 82, "meterWidth": 86, "meterHeight": 12,
				"trackWidth": 3, "trackTop": 4, "trackBottom": 4, "segmentGap": 2},
			"button": {"label": "Button", "mode": "toggle", "value": _VALUE_01, "on": {}, "receive": [],
				"motion": {"resetOnDoubleTap": false}},
			"fader": {"label": "Level", "value": _VALUE_FADER, "on": {}, "receive": []},
			# The meter only shows what the device sends: no scripts.
			"meter": {"label": "VU", "value": _VALUE_01, "receive": _VU_IN_RULES},
		},
	},
	"encoder": {
		"name": "Encoder 1-layer", "category": "basic",
		"size": [1, 1], "sizes": [[1, 1], [2, 2], [3, 3]],
		"events": ["change", "touch", "release"],
		"props": [
			{"key": "motion.drag", "label": "Drag", "kind": "choice", "options": ["vertical", "horizontal", "circular"]},
			{"key": "motion.endless", "label": "Endless", "kind": "bool"},
			{"key": "style.color", "label": "Color", "kind": "color", "theme": "primary"},
		],
		"defaults": {"value": _VALUE_01,
			"motion": {"endless": false, "angleRange": 270, "drag": "vertical",
				"sensitivity": 1.0, "acceleration": true,
				"resetOnDoubleTap": true, "sendInterval": 20},
			"on": {}, "receive": []},
	},
	"dual_encoder": {
		"name": "Encoder 2-layer", "category": "basic",
		"size": [2, 2], "sizes": [[1, 1], [2, 2], [3, 3]],
		"parts": ["outer", "inner"],
		"events": ["change", "touch", "release"],
		"props": [
			{"key": "outer.label", "label": "Outer name", "kind": "text"},
			{"key": "inner.label", "label": "Inner name", "kind": "text"},
			{"key": "motion.drag", "label": "Drag", "kind": "choice", "options": ["vertical", "horizontal", "circular"]},
			{"key": "outer.motion.endless", "label": "Outer endless", "kind": "bool"},
			{"key": "inner.motion.endless", "label": "Inner endless", "kind": "bool"},
			{"key": "style.color", "label": "Outer color", "kind": "color", "theme": "primary"},
			{"key": "style.innerColor", "label": "Inner color", "kind": "color", "theme": "secondary"},
		],
		"defaults": {
			"motion": {"drag": "vertical", "sensitivity": 1.0, "acceleration": true,
				"resetOnDoubleTap": true, "sendInterval": 20},
			"outer": {"label": "Freq", "value": _VALUE_01,
				"motion": {"endless": false, "angleRange": 270}, "on": {}, "receive": []},
			"inner": {"label": "Gain", "value": _VALUE_01,
				"motion": {"endless": false, "angleRange": 270}, "on": {}, "receive": []},
		},
	},
	"label": {
		"name": "Label", "category": "display",
		"size": [2, 1],
		"events": [],
		"props": [
			{"key": "style.text", "label": "Text", "kind": "text"},
			{"key": "style.align", "label": "Align", "kind": "choice", "options": ["center", "left", "right"]},
			{"key": "remote", "label": "Remote editor role (shows the remote / page)", "kind": "choice", "options": ["none", "id_name", "page_name"]},
			{"key": "login", "label": "Login page role (message: why a login failed; project: name and version)", "kind": "choice", "options": ["none", "message", "project"]},
			{"key": "macro", "label": "Macro editor role (a field's name)", "kind": "choice", "options": ["none", "slot_cap", "port_cap", "set_cap", "velocity_cap"]},
			{"key": "style.fontSize", "label": "Font size", "kind": "int", "min": 6, "max": 200, "theme": "fontSize"},
			{"key": "style.fontWeight", "label": "Font weight", "kind": "choice", "options": ["normal", "bold", "light"], "theme": "fontWeight"},
			{"key": "style.textColor", "label": "Text color", "kind": "color", "theme": "text"},
			{"key": "style.textOutline", "label": "Outline (px)", "kind": "int", "min": 0, "max": 20, "theme": "textOutline"},
			{"key": "style.textOutlineColor", "label": "Outline color", "kind": "color", "theme": "textOutlineColor"},
			{"key": "style.textShadow", "label": "Shadow (px)", "kind": "int", "min": 0, "max": 20, "theme": "textShadow"},
			{"key": "style.textShadowColor", "label": "Shadow color", "kind": "color", "theme": "textShadowColor"},
			{"key": "style.textShadowBlur", "label": "Shadow blur (px)", "kind": "int", "min": 0, "max": 20, "theme": "textShadowBlur"},
			{"key": "showWith", "label": "Show only while these buttons are lit (ids, comma separated)", "kind": "text"},
			{"key": "textWhen", "label": "Text while a button is lit, one per line (id: text)", "kind": "lines"},
			{"key": "hideWith", "label": "Hide while these buttons are all lit (ids, comma separated)", "kind": "text"},
		],
		"defaults": {"style": {"text": "Label"}, "receive": []},
	},
	# A list shown as rows of cells under a header row. A row is one item,
	# not a set of buttons: pressing anywhere on it picks it, and the value
	# becomes its number in the list (1 = first item, 0 = none). Each body row
	# is one grid cell tall, so a block ch cells tall shows ch - 1 rows; a
	# longer list scrolls (wheel or drag). At most "maxItems" items.
	"table": {
		"name": "List table", "category": "display",
		"size": [8, 4],
		"events": ["press", "change"],
		"props": [
			{"key": "columns", "label": "Columns, one per line (title:width, or title:width:number / :switch / :account_id / :account_pw; width 0 = hidden)", "kind": "lines"},
			{"key": "items", "label": "Rows, one per line (cells split by |; a switch cell is 1 or 0)", "kind": "lines"},
			{"key": "order", "label": "Rows can be dragged to a new place", "kind": "bool"},
			{"key": "store", "label": "Store name (keeps the row order and switches)", "kind": "text"},
			{"key": "storeAuto", "label": "Saves on every change", "kind": "bool"},
			{"key": "maxItems", "label": "Most items (rows past it are not shown)", "kind": "int", "min": 1, "max": 10000},
			{"key": "source", "label": "Rows from site data (none = Rows above)", "kind": "choice", "options": ["none", "timers", "holidays", "macro_events", "macro_funcs"]},
			{"key": "macro", "label": "Macro editor role", "kind": "choice", "options": ["none", "funcs", "list"]},
			{"key": "idMaxLength", "label": "Login id: most letters (account_id column)", "kind": "int", "min": 1, "max": 100},
			{"key": "pwMinLength", "label": "Password: fewest letters (account_pw column)", "kind": "int", "min": 1, "max": 100},
			{"key": "reservedIds", "label": "Login ids not allowed, one per line", "kind": "lines"},
			{"key": "style.fontSize", "label": "Font size", "kind": "int", "min": 6, "max": 200, "theme": "fontSize"},
			{"key": "style.fontWeight", "label": "Font weight", "kind": "choice", "options": ["normal", "bold", "light"], "theme": "fontWeight"},
			{"key": "style.headerColor", "label": "Header text color", "kind": "color", "theme": "text"},
			{"key": "style.textColor", "label": "Row text color", "kind": "color", "theme": "text"},
			{"key": "style.barColor", "label": "Scroll bar color (empty = row text color, half seen)", "kind": "color"},
			{"key": "style.cellAlign", "label": "Row text align (left keeps leading spaces)", "kind": "choice", "options": ["center", "left", "right"]},
			{"key": "style.background", "label": "Row color", "kind": "color", "theme": "surface"},
			{"key": "style.color", "label": "Picked row color", "kind": "color", "theme": "primary"},
			{"key": "style.switchColor", "label": "Switch on color", "kind": "color", "theme": "ok"},
			{"key": "style.colGap", "label": "Gap between cells (px)", "kind": "int", "min": 0, "max": 100, "theme": "tableColGap"},
			{"key": "style.rowGap", "label": "Gap between rows (px)", "kind": "int", "min": 0, "max": 100, "theme": "tableRowGap"},
			{"key": "style.radius", "label": "Corner radius (px)", "kind": "int", "min": 0, "max": 100},
		],
		"defaults": {"columns": ["No:1", "Name:3"], "items": [], "maxItems": 100,
			"style": {"radius": 4},
			"value": {"min": 0, "max": 100, "step": 1, "default": 0},
			"on": {}, "receive": []},
	},
	"led": {
		"name": "LED", "category": "display",
		"size": [1, 1],
		"events": [],
		"props": [
			{"key": "style.color", "label": "Color", "kind": "color", "theme": "ok"},
			{"key": "net", "label": "Network role (status: lit while the TCP connection is up)", "kind": "choice", "options": ["none", "status"]},
		],
		"defaults": {"value": _VALUE_01, "receive": []},
	},
	"meter": {
		"name": "VU Meter", "category": "display",
		"size": [1, 4],
		"events": [],
		"props": [
			{"key": "style.segments", "label": "Segments", "kind": "int", "min": 2, "max": 60},
			{"key": "style.yellowCount", "label": "Yellow segments", "kind": "int", "min": 0, "max": 60},
			{"key": "style.redCount", "label": "Red segments", "kind": "int", "min": 0, "max": 60},
			{"key": "style.color", "label": "Low color", "kind": "color", "theme": "ok"},
			{"key": "style.warnColor", "label": "Mid color", "kind": "color", "theme": "warning"},
			{"key": "style.peakColor", "label": "High color", "kind": "color", "theme": "danger"},
		],
		"defaults": {"value": _VALUE_01,
			"style": {"segments": 12, "yellowCount": 3, "redCount": 1},
			"receive": []},
	},
	"image": {
		"name": "Image", "category": "display",
		"size": [2, 2],
		"events": ["press"],
		"props": [
			{"key": "style.image", "label": "Image", "kind": "image"},
			{"key": "style.fit", "label": "Fit", "kind": "choice", "options": ["contain", "cover", "stretch"]},
		],
		"defaults": {"style": {"image": "", "fit": "contain"}, "on": {}},
	},
	"background": {
		"name": "Background", "category": "display",
		"size": [4, 3], "layer": "back",
		"events": [],
		"props": [
			{"key": "style.image", "label": "Image", "kind": "image"},
			{"key": "area", "label": "Area", "kind": "choice", "options": ["full", "cells"]},
			{"key": "style.fit", "label": "Fit", "kind": "choice", "options": ["cover", "contain", "stretch"]},
			{"key": "style.opacity", "label": "Opacity (%)", "kind": "int", "min": 0, "max": 100},
			{"key": "style.background", "label": "Fill color", "kind": "color", "theme": "background"},
		],
		"defaults": {"area": "full", "style": {"image": "", "fit": "cover", "opacity": 100}},
	},
	"panel": {
		"name": "Panel", "category": "structure",
		"size": [4, 3], "container": "strict",
		"events": [],
		"props": [
			{"key": "title", "label": "Title", "kind": "text"},
			{"key": "style.background", "label": "Background", "kind": "color", "theme": "panel.background"},
		],
		"defaults": {"title": "Panel", "children": []},
	},
	"scroll": {
		"name": "Scroll area", "category": "structure",
		"size": [8, 5], "container": "strict",
		"events": [],
		"props": [
			{"key": "bar", "label": "Arrows", "kind": "choice", "options": ["top", "bottom", "none"]},
			{"key": "barStyle", "label": "Bar style", "kind": "choice", "options": ["track", "pages"]},
			{"key": "setup", "label": "Speaker setup role", "kind": "choice", "options": ["none", "map"]},
			{"key": "countFrom", "label": "선번장 (setup map): zones shown follow this widget's value (id; running only)", "kind": "text"},
			{"key": "countScale", "label": "… zones per 1 of that value", "kind": "int", "min": 0, "max": 1024},
			{"key": "countAdd", "label": "… plus this many zones", "kind": "int", "min": -1024, "max": 1024},
			{"key": "step", "label": "Arrow step (columns, 0 = half)", "kind": "int", "min": 0, "max": 256},
			{"key": "bankButtons", "label": "Bank buttons", "kind": "bool"},
			{"key": "bank", "label": "Bank size (columns, 0 = view)", "kind": "int", "min": 0, "max": 256},
			{"key": "bankLabel", "label": "Bank labels", "kind": "choice", "options": ["range", "number"]},
			{"key": "bankNames", "label": "Bank names (a, b, …)", "kind": "text"},
			{"key": "showWith", "label": "Show only while these buttons are lit (ids, comma separated)", "kind": "text"},
			{"key": "hideWith", "label": "Hide while these buttons are all lit (ids, comma separated)", "kind": "text"},
			{"key": "style.color", "label": "Arrow color", "kind": "color", "theme": "primary"},
			{"key": "style.background", "label": "Background", "kind": "color", "theme": "background"},
		],
		"defaults": {"bar": "top", "step": 0, "bankButtons": true, "bank": 0, "bankLabel": "range", "bankNames": "",
			"grid": {"cols": 64}, "children": []},
	},
	"group": {
		"name": "Group", "category": "structure", "palette": false,
		"size": [2, 2], "container": "free",
		"events": [],
		"props": [],
		"defaults": {"params": {}, "children": []},
	},
	# One block drawn "count" times, numbered: 64 devices of 16 zones each
	# from one device block. Only the first copy is stored and edited; the
	# others are made from it (GuiPackage.refresh_repeats). Made with the
	# Builder's Repeat command, not from the palette.
	"repeat": {
		"name": "Repeat", "category": "structure", "palette": false,
		"size": [1, 1], "container": "free",
		"events": [],
		"props": [
			{"key": "count", "label": "Copies (0 = none)", "kind": "int", "min": 0, "max": 1024},
			{"key": "countInBanks", "label": "Counted in banks (in a scroll area's settings)", "kind": "bool"},
			{"key": "countFrom", "label": "Copies shown follow this widget's value (id; running only)", "kind": "text"},
			{"key": "countScale", "label": "… copies per 1 of that value", "kind": "int", "min": 0, "max": 1024},
			{"key": "countAdd", "label": "… plus this many copies", "kind": "int", "min": -1024, "max": 1024},
			{"key": "param", "label": "Number name ($)", "kind": "text"},
			{"key": "start", "label": "First number", "kind": "int", "min": 0, "max": 100000},
			{"key": "across", "label": "Across per bank", "kind": "int", "min": 1, "max": 1024},
			{"key": "down", "label": "Down per bank", "kind": "int", "min": 1, "max": 1024},
			{"key": "spaceCols", "label": "Space between (columns)", "kind": "int", "min": 0, "max": 64},
			{"key": "spaceRows", "label": "Space between (rows)", "kind": "int", "min": 0, "max": 64},
			{"key": "numbering", "label": "Numbers in outer copies", "kind": "choice", "options": ["restart", "continue"]},
			{"key": "bankCols", "label": "Bank width (columns, 0 = as filled)", "kind": "int", "min": 0, "max": 256},
			{"key": "names", "label": "Names, one per line ($<number name>Name)", "kind": "lines"},
		],
		"defaults": {"count": 4, "param": "n", "start": 1, "across": 4, "down": 1,
			"spaceCols": 0, "spaceRows": 0, "children": []},
	},
}


static func has(type: String) -> bool:
	return TYPES.has(type)


## The property paths ("fader.value.max", "style.meterWidth") that are set
## once for all widgets of [param type] (editing one changes every one).
static func shared(type: String) -> Array:
	return info(type).get("shared", [])


static func info(type: String) -> Dictionary:
	return TYPES.get(type, {})


## Types shown in the palette under [param category], in table order.
static func in_category(category: String) -> Array[String]:
	var out: Array[String] = []
	for type: String in TYPES:
		var t: Dictionary = TYPES[type]
		if t["category"] == category and t.get("palette", true):
			out.append(type)
	return out


## The palette's ready-made sizes for [param type].
static func presets(type: String) -> Array:
	return info(type).get("presets", [info(type).get("size", [1, 1])])


## Everything the palette offers for [param type]: one item per preset size,
## then the variants. Each item is {"name", "size" (Vector2i), "set", "id"};
## "set" and "id" are empty for plain presets.
static func palette_items(type: String) -> Array[Dictionary]:
	var t := info(type)
	var items: Array[Dictionary] = []
	var sized := presets(type).size() > 1
	for p: Array in presets(type):
		# The size goes in the name only to tell several presets apart.
		var label: String = t.get("name", type)
		if sized:
			label = "%s  %dx%d" % [label, p[0], p[1]]
		items.append({"name": label,
			"size": Vector2i(p[0], p[1]), "set": {}, "id": ""})
	for v: Dictionary in t.get("variants", []):
		items.append({"name": v["name"], "size": Vector2i(v["size"][0], v["size"][1]),
			"set": v.get("set", {}), "id": v.get("id", "")})
	return items


## Writes [param fields] into [param widget], merging nested Dictionaries
## (so setting style.icon keeps style's other keys).
static func apply_fields(widget: Dictionary, fields: Dictionary) -> void:
	for key: String in fields:
		if fields[key] is Dictionary and widget.get(key) is Dictionary:
			apply_fields(widget[key], fields[key])
		else:
			widget[key] = fields[key].duplicate(true) if fields[key] is Dictionary else fields[key]


## True for background types (see "layer" above).
static func is_back(type: String) -> bool:
	return info(type).get("layer", "") == "back"


## Value part names, or [] for a widget with one value.
static func parts(type: String) -> Array:
	return info(type).get("parts", [])


static func events(type: String) -> Array:
	return info(type).get("events", [])


## "strict", "free" or "" for widgets that hold nothing.
static func container(type: String) -> String:
	return info(type).get("container", "")


## A new widget's fields apart from id, type and position.
static func defaults(type: String) -> Dictionary:
	var size: Array = info(type).get("size", [1, 1])
	var d: Dictionary = info(type).get("defaults", {}).duplicate(true)
	d["cw"] = size[0]
	d["ch"] = size[1]
	return d


## The sizes [param type] may take in a strict container, or [] for any.
static func sizes(type: String) -> Array:
	return info(type).get("sizes", [])


## The allowed size closest to [param want] (in cells). With no size list,
## [param want] itself, at least 1x1.
static func nearest_size(type: String, want: Vector2i) -> Vector2i:
	want = want.max(Vector2i.ONE)
	var best := want
	var best_gap := 1 << 30
	for s: Array in sizes(type):
		var gap := absi(s[0] - want.x) + absi(s[1] - want.y)
		if gap < best_gap:
			best = Vector2i(s[0], s[1])
			best_gap = gap
	return best
