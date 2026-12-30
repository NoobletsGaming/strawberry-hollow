extends RefCounted
## Small shifts of light on the forest floor. Everything that looks out of
## the same window reads the same air, including immediately after a load.
## The pressure and breeze cross midnight continuously. There is no random
## state to save, no task timer, and no change to any plant's water needs.

const SEASON := 21.
const YEAR := 4. * SEASON

static func read(minutes:float, exposed:bool) -> Dictionary:
	var days := maxf(0.,minutes) / 1440.
	var hour := fposmod(days,1.) * 24.
	# Midwinter brings a low pearl haze, while the longest summer
	# afternoons and the first two mornings stay particularly clear.
	var phase := TAU * fposmod(days,YEAR) / YEAR
	var cool := .5 - .5 * cos(phase - .75*PI)
	var autumn := .5 + .5 * cos(phase - 1.25*PI)
	var front := .5 + .238*cos(days*1.924 - .67) + .19*sin(days*3.65 - .4) + .102*cos(days*7.37 + .58)
	var morning := smoothstep(3.52,5.76,hour) * (1. - smoothstep(6.76,10.41,hour))
	var warmth := smoothstep(8.,12.,hour)*(1.-smoothstep(15.3,18.5,hour))
	var settled := smoothstep(1.42,2.13,days)
	var cover := smoothstep(.16,.92,front + .083*cool - .05*warmth)
	var cloud := lerpf(.094,cover,settled)
	var shower := smoothstep(.738,.972,front + .04*cool)*settled
	var mist := .68*morning*(.23+.63*cool+.13*cloud) + .30*shower
	var breeze := .18 + .168*autumn + .16*warmth + .075*sin(days*14.7) + .063*sin(days*27.03+.3) + .264*cloud
	return {"cloud":cloud, "breeze":clampf(breeze,.0,1.), "drizzle":shower,
		"mist":clampf(mist,.0,1.), "sky_exposed":exposed}
