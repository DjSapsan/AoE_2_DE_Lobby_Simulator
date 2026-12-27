extends Node

# Ongoing matches from aoe2lobby, followed the way its own page does it: all matches arrive on
# connect, then changes about every 10 s. The server sends the matches only with permessage-deflate,
# which WebSocketPeer doesn't support, hence the websocket over TCP/TLS.

@onready var browser = %Browser
@onready var status = %Status
@onready var specSwitch = %LobbyOrSpec

const USER_AGENT := "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:162.0) Gecko/20100101 Firefox/162.0"
const CONNECT_MSEC := 4000	# for each address of the server
const TIMEOUT_MSEC := 15000	# silence allowed until the matches arrive
const SILENCE_MSEC := 60000	# and afterwards
const IGNORED := ["themes", "cuinum", "spectate_player_remove", "spectate_elo_update", "player_status"]
const MATCH_FIELDS := "state description observers start_time matchid ai_difficulty cheats custom_map data_mod dm_max_elo dm_min_elo ending_age ew_mode full_tech_tree game hide_civilizations lock_teams mapid map_name mode password population ranked_dm record regicide_mode rematch resources reveal_map server shared_exploration size speed starting_age sudden_death_mode team_positions team_together treaty_length turbo_mode open_slots map_type lock_speed origin victory_threshold victory antiquity_mode selected_content allowed_civs scenario ai slots_taken slots_total slots match_typeid steam_lobbyid observable observer_delay host_profileid"

enum {CLOSED, RESOLVING, CONNECTING, HANDSHAKING, UPGRADING, OPEN}

var state := CLOSED
var host: String
var path: String
var resolveId: int
var addresses: Array
var tcp: StreamPeerTCP
var tls: StreamPeerTLS
var attemptTime := 0
var lastData := 0
var rx := PackedByteArray()
var msg := PackedByteArray()
var msgCompressed := false
var inflater: StreamPeerGZIP
var noContextTakeover := false
var crypto := Crypto.new()

var queue: Array = []	# received messages: [data, compressed]
var parseTask := -1
var parsed: Array = []	# filled by the parse task
var matches: Dictionary = {}	# all ongoing matches by id
var loaded := false
var reported: Dictionary = {}

func _ready():
	set_process(false)

func _exit_tree():
	close()

func requestSpecs():
	var limit := SILENCE_MSEC if loaded else TIMEOUT_MSEC
	if state == CLOSED or Time.get_ticks_msec() - lastData > limit:
		connectToSpecSite()
	elif loaded:
		publish()
	else:
		showStatus("Loading ongoing matches...")

func publish():
	browser.refreshSpecs(matches)
	if Global.ACTIVE_BROWSER_ID == 1:
		status.showAmountOfSpecs()

func showStatus(txt: String, code := 0):
	if Global.ACTIVE_BROWSER_ID == 1:
		status.changeStatus(txt, code)

func connectToSpecSite():
	close()
	var url := Global.URL_SPEC_WSS.trim_prefix("wss://")
	host = url.get_slice("/", 0)
	path = url.substr(host.length())
	rx.clear()
	inflater = null
	loaded = false
	matches = {}
	resolveId = IP.resolve_hostname_queue_item(host)
	lastData = Time.get_ticks_msec()
	state = RESOLVING
	set_process(true)
	showStatus("Loading ongoing matches...")

func close():
	if state == RESOLVING:
		IP.erase_resolve_item(resolveId)
	if parseTask != -1:
		WorkerThreadPool.wait_for_task_completion(parseTask)
		parseTask = -1
	queue.clear()
	if tcp:
		tcp.disconnect_from_host()
	tcp = null
	tls = null
	state = CLOSED
	set_process(false)

func fail(reason: String):
	close()
	push_warning("aoe2lobby: " + reason)
	showStatus("Error loading ongoing matches: " + reason, 1)

func _process(_delta):
	match state:
		RESOLVING:
			var s := IP.get_resolve_item_status(resolveId)
			if s == IP.RESOLVER_STATUS_DONE:
				addresses = IP.get_resolve_item_addresses(resolveId)
				IP.erase_resolve_item(resolveId)
				state = CONNECTING
				connectNext()
			elif s != IP.RESOLVER_STATUS_WAITING:
				fail("DNS")
		CONNECTING:
			tcp.poll()
			var s := tcp.get_status()
			if s == StreamPeerTCP.STATUS_CONNECTED:
				tls = StreamPeerTLS.new()
				tls.connect_to_stream(tcp, host)
				state = HANDSHAKING
			elif s != StreamPeerTCP.STATUS_CONNECTING or Time.get_ticks_msec() - attemptTime > CONNECT_MSEC:
				connectNext()
		HANDSHAKING:
			tls.poll()
			var s := tls.get_status()
			if s == StreamPeerTLS.STATUS_CONNECTED:
				var key := Marshalls.raw_to_base64(crypto.generate_random_bytes(16))
				tls.put_data(("GET %s HTTP/1.1\r\nHost: %s\r\nUser-Agent: %s\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: %s\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Extensions: permessage-deflate\r\n\r\n" % [path, host, USER_AGENT, key]).to_utf8_buffer())
				state = UPGRADING
			elif s != StreamPeerTLS.STATUS_HANDSHAKING:
				fail("TLS")
		UPGRADING, OPEN:
			read()

	if state != CLOSED and Time.get_ticks_msec() - lastData > (SILENCE_MSEC if loaded else TIMEOUT_MSEC):
		fail("timed out")
	if state != CLOSED:
		handleQueue()

# the next address, a network can have broken IPv6
func connectNext():
	if addresses.is_empty():
		fail("no connection")
		return
	tcp = StreamPeerTCP.new()
	attemptTime = Time.get_ticks_msec()
	lastData = attemptTime
	tcp.connect_to_host(addresses.pop_front(), 443)

func read():
	tls.poll()
	while tls.get_status() == StreamPeerTLS.STATUS_CONNECTED and tls.get_available_bytes() > 0:
		rx.append_array(tls.get_partial_data(tls.get_available_bytes())[1])
		lastData = Time.get_ticks_msec()
		tls.poll()
	if state == UPGRADING:
		var end := rx.find(10)
		while end > 1 and not (rx[end - 1] == 13 and rx[end - 2] == 10):
			end = rx.find(10, end + 1)
		if end > 1:
			var head := rx.slice(0, end).get_string_from_utf8()
			rx = rx.slice(end + 1)
			if not head.begins_with("HTTP/1.1 101"):
				fail(head.get_slice("\r\n", 0))
				return
			noContextTakeover = head.contains("server_no_context_takeover")
			state = OPEN
	if state == OPEN:
		parseFrames()
	if state != CLOSED and tls.get_status() != StreamPeerTLS.STATUS_CONNECTED:
		handleQueue()
		fail("connection lost")

func parseFrames():
	while rx.size() >= 2:
		var b0 := rx[0]
		var size := rx[1] & 0x7F
		var off := 2
		if size == 126:
			if rx.size() < 4:
				return
			size = rx[2] << 8 | rx[3]
			off = 4
		elif size == 127:
			if rx.size() < 10:
				return
			size = 0
			for i in range(2, 10):
				size = size << 8 | rx[i]
			off = 10
		if rx.size() < off + size:
			return
		var payload := rx.slice(off, off + size)
		rx = rx.slice(off + size)
		var op := b0 & 0x0F
		if op == 9:
			sendFrame(10, payload)
		elif op == 8:
			sendFrame(8, payload.slice(0, 2))
			fail("closed " + str(payload[0] << 8 | payload[1] if payload.size() >= 2 else -1))
			return
		elif op < 3:
			if op != 0:
				msg = PackedByteArray()
				msgCompressed = b0 & 0x40 != 0
			msg.append_array(payload)
			if b0 & 0x80:
				queue.append([msg, msgCompressed])

func sendFrame(op: int, payload: PackedByteArray):
	var mask := crypto.generate_random_bytes(4)
	var frame := PackedByteArray([0x80 | op])
	if payload.size() < 126:
		frame.append(0x80 | payload.size())
	else:
		frame.append_array(PackedByteArray([0xFE, payload.size() >> 8, payload.size() & 0xFF]))
	frame.append_array(mask)
	for i in payload.size():
		frame.append(payload[i] ^ mask[i % 4])
	tls.put_data(frame)

# unpacking and parsing all matches takes too long for the main thread, one message at a time
# keeps them in order
func handleQueue():
	if parseTask != -1:
		if not WorkerThreadPool.is_task_completed(parseTask):
			return
		WorkerThreadPool.wait_for_task_completion(parseTask)
		parseTask = -1
		if not parsed[0] is Dictionary:
			fail("unreadable message")
			return
		onMessage(parsed[0])
	if not queue.is_empty():
		var message: Array = queue.pop_front()
		var result := []
		parsed = result
		var job := func():
			var data: PackedByteArray = inflate(message[0]) if message[1] else message[0]
			result.append(JSON.parse_string(data.get_string_from_utf8()))
		parseTask = WorkerThreadPool.add_task(job)

# permessage-deflate is raw deflate: fake a zlib header once, re-append the stripped 00 00 FF FF tail per message
func inflate(data: PackedByteArray) -> PackedByteArray:
	if inflater == null or noContextTakeover:
		inflater = StreamPeerGZIP.new()
		inflater.start_decompression(true, 1 << 20)
		inflater.put_data(PackedByteArray([0x78, 0x9C]))
	var input := data + PackedByteArray([0, 0, 0xFF, 0xFF])
	var out := PackedByteArray()
	var off := 0
	while off < input.size():
		var r := inflater.put_partial_data(input.slice(off))
		var chunk: PackedByteArray = inflater.get_partial_data(inflater.get_available_bytes())[1]
		if r[0] != OK or (r[1] == 0 and chunk.is_empty()):
			return PackedByteArray()
		off += r[1]
		out.append_array(chunk)
	return out

func onMessage(data: Dictionary):
	var changed := false
	for key in data:
		var value = data[key]
		match key:
			"schema":
				LobbyClass.specSchema = value
			"spectate_match_all":
				matches = value
				loaded = true
				checkFields(matches)
				publish()
			"spectate_match_update":
				matches.merge(value, true)
				checkFields(value)
				changed = true
			"spectate_match_remove":
				for id in value:
					matches.erase(str(id))
				changed = true
			"spectate_observers_update":
				for id in value:
					if matches.has(id):
						matches[id].observers = value[id].observers
			_:
				if not key in IGNORED:
					report("message " + key)
	# with auto-refresh off the list changes only on request
	if changed and loaded and specSwitch.isAutorefresh and Global.ACTIVE_BROWSER_ID == 1:
		publish()

# a change on the server's side shows up here; all matches have the same fields
func checkFields(list: Dictionary):
	if list.is_empty():
		return
	var found: Dictionary = list.values()[0]
	var known := MATCH_FIELDS.split(" ")
	for field in found:
		if not field in known:
			report("new field " + field)
	for field in known:
		if not found.has(field):
			report("missing field " + field)

func report(what: String):
	if not reported.has(what):
		reported[what] = true
		push_warning("aoe2lobby changed: " + what)
