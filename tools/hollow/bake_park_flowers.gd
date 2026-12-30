extends "res://tools/hollow/bake_cherry.gd"
const BANK := preload("res://tools/hollow/street/parkside.gd")

func _pack() -> void:
	var err := _save(BANK.new().drift(18936,true,6),"oak_bank")
	if err==OK: err=_save(BANK.new().drift(4795,false,4),"daisy_verge")
	print("Park flowers ",error_string(err))
	quit(err)
