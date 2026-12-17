class_name Train
extends RefCounted

enum Phase { DWELL, RUN, OFF }

const CAR_GAP := 0.5

var id := 0
var kind := "emu"
var livery := "lagoon"
var car_kinds: Array[String] = []
var car_flip: Array[bool] = []
var car_len: Array[float] = []
var car_seats: Array[PackedByteArray] = []
var length := 0.0
var head := 0.0
var dir := 1.0
var v := 0.0
var phase := Phase.DWELL
var station := 0
var target := -1
var leg := 0
var arrived_at := 0.0
var depart_at := 0.0
var plan_index := 0
var plan_t := 0.0
var door := 0.0
var door_cmd := false
var door_o := Vector2.ZERO
var door_closing_warned := false
var held := ""
var limit_s := INF
var obstacle_d := INF
var obstacle_node: Object = null
var emergency := false
var horn_t := 0.0
var scan_t := 0.0
var pending: Array[Dictionary] = []
var trip := 0
var distance := 0.0
var holding_block := false
var delay := 0.0
var plan_arr := 0.0


func lane() -> int:
	return 1 if dir < 0.0 else 0


func extent() -> Vector2:
	if dir > 0.0:
		return Vector2(head - length, head)
	return Vector2(head, head + length)


func tail() -> float:
	return head - dir * length


func car_center_offset(i: int) -> float:
	var acc := 0.0
	for j in i:
		acc += car_len[j] + CAR_GAP
	return length * 0.5 - acc - car_len[i] * 0.5


func car_s(i: int) -> float:
	var mid := head - dir * length * 0.5
	return mid + car_center_offset(i)


func seat_count() -> int:
	var n := 0
	for s in car_seats:
		n += s.size()
	return n


func occupied_count() -> int:
	var n := 0
	for s in car_seats:
		for b in s:
			if b != 0:
				n += 1
	return n


func destination_station(last: int) -> int:
	return last if dir > 0.0 else 0


func freight() -> bool:
	return kind == "freight"


func moving() -> bool:
	return absf(v) > 0.05
