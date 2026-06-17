transcript on
if {[file exists rtl_work]} {
	vdel -lib rtl_work -all
}
vlib rtl_work
vmap work rtl_work

vlog -vlog01compat -work work +incdir+D:/kyrsach_MP_MK/snake_game {D:/kyrsach_MP_MK/snake_game/hdmi_pll_multi.vo}
vlog -vlog01compat -work work +incdir+D:/kyrsach_MP_MK/snake_game/hdmi_pll_multi {D:/kyrsach_MP_MK/snake_game/hdmi_pll_multi/hdmi_pll_multi_0002.v}
vlog -sv -work work +incdir+D:/kyrsach_MP_MK/snake_game {D:/kyrsach_MP_MK/snake_game/video_timing_multi.sv}
vlog -sv -work work +incdir+D:/kyrsach_MP_MK/snake_game {D:/kyrsach_MP_MK/snake_game/top.sv}

