extends RefCounted
## BatLab tuning: every dial in the game lives here.
## Change a number, save, run again. 1 unit = 1 foot.
## Player is on the -z side, opponent on +z, net at z = 0, y is up.
## Spin is written (side, top/back), each -1..1: top/back above 0 is topspin,
## below 0 is backspin; side above 0 swerves towards +x first (LEFT on screen).

# ---------------- World ----------------
const TABLE_HALF_WIDTH := 2.5        # table is 5 wide (x from -2.5 to 2.5)
const TABLE_HALF_LENGTH := 4.5       # table is 9 long (z from -4.5 to 4.5)
const TABLE_TOP_Y := 2.498           # height of the playing surface
const TABLE_THICKNESS := 0.246       # table slab thickness (its sides can be hit)
const NET_WIDTH := 6.156             # net is wider than the table
const NET_HEIGHT := 0.506            # net height above the table top
const NET_THICKNESS := 0.02          # net is a very thin box
const BALL_RADIUS := 0.079           # ball radius
const GRAVITY := -9.8                # units/s^2, deliberately low: floaty arcs
const FIXED_DT := 1.0 / 240.0        # ball simulation step (seconds)
const FLOOR_Y := 0.0                 # the floor; a ball touching it ends the point
const OUT_X := 10.0                  # ball further sideways than this is out
const OUT_Z := 13.0                  # ball further along the table than this is out

# ---------------- Bounce and net ----------------
const RALLY_E := 0.5                 # rally bounce: vy becomes -sqrt(1-e)*vy (keeps ~71%)
const RALLY_MU := 0.25               # rally bounce friction
const SERVE_E := 0.3                 # serve bounces: keeps ~84% of vertical speed
const SERVE_MU := 0.12               # serve bounce friction
const FRICTION_FACTOR := 2.5         # grip F = this * mu * (1+sqrt(1-e)) * |vy|
const FRICTION_FAST_SHARE := 0.4     # a ball faster than F loses this share of F
const FRICTION_SLOW_KEEP := 0.6      # a ball slower than F keeps this share of its flat speed
const NET_BOUNCE := 0.5              # share of speed kept when the ball comes off the net

# ---------------- Spin in flight ----------------
const SPIN_TICK := 0.01              # the "per tick" spin numbers below assume this tick length
const TOPSPIN_SPEED_UP := 2.0        # full topspin: flat speed times this right after the hit
const TOPSPIN_LIFT_KEEP := 0.6       # full topspin: upward speed times this right after the hit
const TOPSPIN_DIP_QUICKEN := 0.8     # full topspin on a flat shot: dips in this share of the time
const TOPSPIN_DIP_VY_LOW := 1.0      # launches rising slower than this get the full quicken
const TOPSPIN_DIP_VY_RANGE := 6.0    # ...fading to none over this much more upward speed
const TOPSPIN_BOUNCE_KEEP := 0.7     # topspin first bounce: flat speed times this
const TOPSPIN_BOUNCE_LIFT_KEEP := 0.7  # full topspin first bounce: upward speed times this
const BACKSPIN_SPEED_KEEP := 0.7     # full backspin: flat speed times this right after the hit
const BACKSPIN_LIFT_UP := 1.3        # full backspin: vertical speed times this right after the hit
const BACKSPIN_BOUNCE_LIFT_KEEP := 0.8  # full backspin first bounce: upward speed times this
const BACKSPIN_KEEP_TOWARDS_FAR := 0.2   # full backspin first bounce, ball going to +z: flat speed times this
const BACKSPIN_KEEP_TOWARDS_NEAR := -0.2 # same, ball going to -z (below 0 = it comes back towards the net)
const SPIN_BOUNCE_KEEP := 0.8        # spin left after each bounce
const SPIN_TICK_KEEP := 0.99         # spin left after each tick once the ball has bounced
const SPIN_OFF_BELOW := 0.01         # spin smaller than this is switched off
const SIDE_CURVE_SPEED := 6.0        # sideways swerve speed (ft/s) at full sidespin
const SIDE_BOUNCE_KEEP := 0.8        # sidespin bounce (no backspin): whole velocity times this
const SIDE_PUSH_MAX_TIME := 0.5      # ...then a sideways push for up to this long at full sidespin
const SIDE_PUSH_PER_TICK := 0.1      # sideways speed added per tick during that push
const SIDE_KICK_MAX := 0.5           # sidespin + backspin bounce: starting sideways kick per tick
const SIDE_KICK_FADE := 0.93         # that kick is multiplied by this every tick

# ---------------- Bat: where it goes ----------------
const BAT_PLANE_Y := 3.37            # height of the invisible plane the mouse ray lands on
const MOUSE_CAP_POINT := Vector3(0.0, 2.5, 4.0)  # mouse may not go above this point's screen height
const BAT_Z_MIN := -7.5              # furthest back the bat may go
const BAT_Z_MAX := -0.6              # closest to the net the bat may go
const REQUIRE_HOLD := false          # true = bat is only active while the left button is held
const BAT_HOME := Vector3(0.0, 3.37, -5.5)  # where an inactive bat glides to (REQUIRE_HOLD only)
const BAT_HOME_TIME := 0.3           # seconds that glide takes

# ---------------- Bat: automatic height ----------------
const BAT_REST_Y := 3.37             # height the bat rests at
const BAT_FOLLOW_RANGE := 3.0        # flat distance within which the bat tracks the ball's height
const BAT_FOLLOW_RATE := 120.0       # how fast the bat matches the ball's height
const BAT_REST_RATE := 5.0           # how fast the bat drifts back to rest height
const BAT_MIN_ABOVE_TABLE := 0.4     # lowest bat height over the table = table top + this
const BAT_TABLE_ZONE_Z := 4.8        # |bat z| up to this counts as "over the table"
const BAT_MIN_Y_BEHIND := 1.5        # lowest bat height when behind the table
const BAT_MAX_Y := 6.0               # highest the bat may go
const BAT_TILT_FULL_X := 1.5         # bat is fully tilted when this far from the centre line
const BAT_TILT_MAX_DEG := 90.0       # full tilt in degrees (looks only)

# ---------------- Hitting ----------------
const HIT_TEST_RANGE := 2.5          # only test for a hit when bat and ball are this close
const HIT_SPEED_MULT := 2.0          # how much bat movement grows the hit radius
const HIT_BASE_RADIUS := 0.38        # hit radius of a still bat
const HIT_MAX_RADIUS := 1.5          # hit radius never grows beyond this
const HIT_REFERENCE_FPS := 60.0      # "moved this frame" is measured as if at this frame rate (0 = raw per-frame)
const VOLLEY_LOSES_POINT := true     # touching the ball before it bounces on your side loses the point
const VOLLEY_ONLY_OVER_TABLE := true   # a ball already past the table edge may be touched freely (it is going out anyway)
const VOLLEY_STILL_RADIUS_ONLY := true  # before the bounce only the still-bat radius counts (fewer accidents)
const DOUBLE_HIT_GRACE := 0.3        # seconds after your hit before a second touch counts as a double hit

# ---------------- The shot: where it lands ----------------
const SWIPE_WINDOW := 0.05           # swipe = bat now minus bat this many seconds ago
const SWIPE_DEPTH_RANGE := 6.0       # distance from the net over which swipe scaling fades out
const SWIPE_NET_EXTRA := 5.0         # extra divisor at the net (k = 6 at the net, 1 at 6 back)
const SHOT_MIN_SLOPE := 1.4          # steepest sideways aim: forward/sideways at least this (about 35.5 degrees)
const SHOT_ANGLE_GAIN := 3.0         # small swipes travel less far along their line: min(this * m, 1)
const SHOT_NEAR_Z_SOFT := 0.5        # landing depth of the softest shot
const SHOT_NEAR_Z_HARD := 2.5        # near limit of landing depth at full swipe
const SHOT_BACKSPIN_NEAR_SOFT := 2.0 # same two numbers for a backspin shot
const SHOT_BACKSPIN_NEAR_HARD := 3.0
const SHOT_FAR_Z := 4.275            # deepest landing depth
const SHOT_EXP_LOW_CONTROL := 0.7    # depth curve exponent at CONTROL 0
const SHOT_EXP_HIGH_CONTROL := 1.7   # depth curve exponent at CONTROL 1
const SHOT_EDGE_X := 2.375           # shots a little wide are pulled back to this x
const SHOT_EDGE_MARGIN_LOW := 0.5    # how far wide still gets pulled in, at CONTROL 0
const SHOT_EDGE_MARGIN_HIGH := 1.5   # same, at CONTROL 1
const SHOT_EDGE_DEPTH_LOW := 0.5     # the pull-in only helps shots within this of full depth, at CONTROL 0
const SHOT_EDGE_DEPTH_HIGH := 1.0    # same, at CONTROL 1
const SHOT_OVERREACH_LOW := 1.15     # wide shots are shortened to the side line times this, at CONTROL 0
const SHOT_OVERREACH_HIGH := 1.0     # same, at CONTROL 1
const SHOT_MIN_SPEED := 10.0         # ball speed of the softest shot
const SHOT_MAX_SPEED_LOW := 15.0     # top ball speed at BAT_SPEED 0
const SHOT_MAX_SPEED_HIGH := 30.0    # top ball speed at BAT_SPEED 1
const SHOT_MIN_TIME := 0.4           # shortest flight time
const SHOT_MAX_TIME := 2.5           # longest flight time
const SHOT_HARD_M := 0.7             # swipe strength above this shows "HARD"
const NET_RETRY_STEP := 0.2          # seconds added when a shot would hit the net
const NET_RETRY_MAX := 30            # how many times to try
const NET_RETRY_FINE := 0.15         # stop refining once the step is below this
const NET_CLEAR_MARGIN := 0.03       # planned shots clear the net by at least this much
const NET_CHECK_SECONDS := 5.0       # how far ahead a planned shot is flown

# ---------------- Bat stats (0..1, fixed: there is no equipment) ----------------
const CONTROL := 0.5                 # more = straighter depth curve and more edge help
const BAT_SPEED := 0.5               # more = faster hard shots
const SERVE_POWER := 0.5             # more = faster hard serves
const SPIN_STAT := 0.8               # sidespin in rallies
const TOPSPIN_STAT := 0.8            # topspin
const CHOP_STAT := 0.8               # backspin
const SERVE_SPIN_STAT := 0.8         # sidespin on serves
const STAT_FLOOR := 0.2              # a stat scales spin from this (stat near 0) up to 1 (stat 1)

# ---------------- How the player makes spin ----------------
const TOPSPIN_FROM_M := 0.3          # swipes stronger than this start to carry topspin
const TOPSPIN_M_RANGE := 0.7         # ...reaching full topspin this much higher
const SERVE_AUTO_TOPSPIN := true     # false = strong serve swipes stay plain unless you add spin yourself
const GESTURE_SAMPLE_HZ := 60.0      # pointer positions are sampled this often for the gestures
const GESTURE_REF_HEIGHT := 1920.0   # the pixel numbers below are for a screen this tall; they scale with the window
const CHOP_SAMPLES := 8              # pointer positions remembered for the "slowing down" backspin gesture
const CHOP_MIN_MOVE_PX := 5.0        # moves shorter than this are ignored
const CHOP_MIN_MOVES := 3            # at least this many moves must be left
const CHOP_LAST_MOVE_PX := 15.0      # the newest move must be shorter than this
const CHOP_SLOWDOWN := 0.75          # newest move / third newest must be below this
const CIRCLE_MIN_MOVE_PX := 5.0      # pointer moves shorter than this do not count towards a circle
const CIRCLE_QUARTERS := 4           # quarter turns in a row needed to start sidespin
const CIRCLE_IDLE_TIME := 0.06       # seconds without movement that end the circling
const CIRCLE_FADE_TIME := 1.5        # sidespin fades over this long once circling stops
const KEY_SIDE_CHARGE_TIME := 0.3    # holding A or D reaches full sidespin after this long
const KEY_SIDE_FADE_TIME := 1.5      # and it fades over this long after you let go

# ---------------- Spin lost to where you hit the ball ----------------
const ATTEN_LENGTH := 4.5            # full sidespin needs the hit this far from the net (minus the pad)
const ATTEN_PAD := 0.5               # head start added to the distance from the net
const ATTEN_BODY_HEIGHT := 1.0       # "comfortable" hit height = table top + this
const ATTEN_BACK_HEIGHT_RATE := 2.0  # backspin lost per foot above the comfortable height
const ATTEN_TOP_CEILING := 4.5       # topspin fades towards this height...
const ATTEN_TOP_FLOOR := 0.3         # ...but never below this share
const ATTEN_BACK_WITH_SIDE := 0.4    # backspin kept when the shot also has sidespin
const ATTEN_TOP_SIDE_CUTOFF := 0.3   # sidespin this strong removes all topspin

# ---------------- Meeting the other player's spin ----------------
const SIDE_TURN_MAX_DEG := 20.0      # full incoming sidespin turns your shot by this many degrees
const BACKSPIN_OWN_GAIN := 3.0       # your topspin counts this many times over against incoming backspin
const BACKSPIN_DROP_TARGET := 0.5    # a fully mis-met backspin ball travels this share of the way
const BACKSPIN_LEFTOVER := 0.05      # spin taken off your shot after meeting backspin
const BACKSPIN_DROP_SIDE := 0.3      # ...and your sidespin is cut to this share
const BACKSPIN_DROP_SPEED := 0.15    # ...and your shot speed to this share

# ---------------- Serve ----------------
const SERVE_BALL_Y := 3.5            # height the ball hangs at before a serve
const SERVE_BALL_Z := 5.0            # distance from the net the ball hangs at
const SERVE_BALL_MAX_X := 3.5        # the hanging ball follows the bat sideways up to this
const SERVE_TOSS_VY := 4.5           # upward speed of the toss (left click while the ball hangs)
const SERVE_ARM_DELAY := 0.4         # seconds before the hanging ball can be served
const SERVE_KEEP_ON_TABLE := true    # hold the sideways aim of a serve back so it cannot miss the table sideways
# Plain serve (no spin):
const SERVE_BOUNCE_Z := 3.0          # first bounce: this far from the net on the server's half
const SERVE_SIDE_GAIN := 1.5         # sideways aim = swipe x times this
const SERVE_SIDE_MAX := 1.0          # sideways aim limit
const SERVE_MIN_SPEED := 10.0        # ball speed of the softest serve
const SERVE_MAX_SPEED_LOW := 20.0    # top serve speed at SERVE_POWER 0
const SERVE_MAX_SPEED_HIGH := 30.0   # top serve speed at SERVE_POWER 1
const SERVE_MAX_DEPTH := 4.275       # a serve may land no deeper than this on the far half
const SERVE_RETRY_STEP := 0.04       # seconds changed per try when adjusting a plain serve
const SERVE_RETRY_MAX := 30          # how many times to try
const SERVE_MIN_TIME := 0.04         # shortest time to the first bounce
# Spin serve (used whenever the serve has any spin):
const SPIN_SERVE_TOP_Z_LOW := 3.0    # first bounce distance from the net, no topspin
const SPIN_SERVE_TOP_Z_HIGH := 3.8   # same, full topspin
const SPIN_SERVE_BACK_Z_LOW := 2.0   # first bounce distance from the net, light backspin
const SPIN_SERVE_BACK_Z_HIGH := 1.0  # same, full backspin
const SPIN_SERVE_SIDE_NUDGE := 0.3   # first bounce moves sideways by this times the sidespin
const SPIN_SERVE_TOP_SPEED_MIN := 4.0       # first-leg speed of the softest topspin serve
const SPIN_SERVE_TOP_SPEED_MAX_LOW := 4.0   # first-leg top speed at SERVE_POWER 0
const SPIN_SERVE_TOP_SPEED_MAX_HIGH := 16.0 # first-leg top speed at SERVE_POWER 1
const SPIN_SERVE_TOP_QUICKEN := 1.5  # full topspin divides the first leg's time by this
const SPIN_SERVE_BACK_SPEED_MIN := 7.0      # first-leg speed of the softest backspin serve
const SPIN_SERVE_BACK_SPEED_MAX_LOW := 7.0  # first-leg top speed at SERVE_POWER 0
const SPIN_SERVE_BACK_SPEED_MAX_HIGH := 5.0 # first-leg top speed at SERVE_POWER 1
const SPIN_SERVE_Y_BONUS := 0.1      # any top/backspin on a serve gets this much extra
# Second leg of a spin serve (after its bounce on the server's half):
const SERVE2_TOP_DEPTH_LOW := 2.5    # landing depth past the net, no topspin
const SERVE2_TOP_DEPTH_HIGH := 4.2   # same, full topspin
const SERVE2_TOP_TIME_LOW := 0.9     # time to get there, no topspin (slow)
const SERVE2_TOP_TIME_HIGH := 0.4    # same, full topspin (fast)
const SERVE2_BACK_DEPTH_LOW := 2.0   # landing depth past the net, light backspin
const SERVE2_BACK_DEPTH_HIGH := 1.5  # same, full backspin
const SERVE2_BACK_TIME := 0.8        # time to get there with backspin
const SERVE2_SIDE_SHIFT := 5.0       # the landing spot moves sideways by this times the sidespin
const SERVE2_BACK_SIDE_KEEP := 0.7   # share of sidespin swerve kept on a backspin serve's second leg

# ---------------- Rules ----------------
const POINTS_TO_WIN := 11            # points needed to win
const WIN_MARGIN := 2                # must lead by this many
const SERVES_PER_TURN := 2           # serve changes every this many points (every point from 10-10)
const SUDDEN_DEATH_AT := 15          # at this score each, the next point wins (0 = never)
const POINT_PAUSE := 1.4             # seconds between a point ending and the next serve
const RALLY_TIMEOUT := 12.0          # safety: a ball in the air this long means the point is replayed

# ---------------- Opponent: how it is built ----------------
# Its attributes (all 0..1) are in OPP_LEVELS below. These numbers turn them into behaviour.
const OPP_START_LEVEL := 1           # which level to start on (0, 1 or 2 = keys 1, 2, 3)
const OPP_BAT_SPEED_LOW := 7.0       # bat speed (ft/s) at speed 0
const OPP_BAT_SPEED_HIGH := 40.0     # bat speed at speed 1
const OPP_REACT_SLOW := 0.95         # reaction delay (s) at reactions 0
const OPP_REACT_FAST := 0.05         # reaction delay at reactions 1
const OPP_BALL_SPEED_LOW := 6.0      # ball speed of a shot of power 0 (before the level's pace)
const OPP_BALL_SPEED_HIGH := 40.0    # ball speed of a shot of power 1 (before the level's pace)
const OPP_MIN_TIME := 0.2            # shortest flight time of its shots
const OPP_MAX_TIME := 2.5            # longest flight time of its shots
const OPP_TIRE_COST_WEAK := 0.185    # tiredness added per shot at stamina 0
const OPP_TIRE_COST_FIT := 0.05      # same at stamina 1
const OPP_RECOVER_WEAK := 0.725      # share of a point's tiredness recovered afterwards, stamina 0
const OPP_RECOVER_FIT := 1.0         # same at stamina 1
const OPP_TIRED_FLOOR := 0.5         # fully tired = power and reactions times this
const OPP_POWER_FLOOR := 0.3         # power 0 still gives this much effective power
const OPP_SWING_TIME_SOFT := 0.1     # swing time of the softest shot
const OPP_SWING_TIME_HARD := 0.03    # swing time of the hardest shot
const OPP_DRAWBACK_SOFT := 2.0       # how far it draws the bat back, softest shot (looks only)
const OPP_DRAWBACK_HARD := 4.0       # same, hardest shot
const OPP_FOLLOW_SOFT := 2.0         # follow-through, softest shot (looks only)
const OPP_FOLLOW_HARD := 7.0         # same, hardest shot
const OPP_STROKE_LOOK_SCALE := 0.35  # the stroke lengths above are drawn at this share (looks only)
const OPP_CONTACT_WINDOW := 0.5      # it meets the ball at most this long after the bounce
const OPP_REACH_HEIGHT := 5.0        # highest ball it can reach, agility 0
const OPP_REACH_HEIGHT_GAIN := 2.0   # extra at agility 1
const OPP_REACH_DEPTH := 6.0         # furthest from the net it can reach, agility 0
const OPP_REACH_DEPTH_GAIN := 3.0    # extra at agility 1
const OPP_REACH_WIDTH := 3.0         # furthest from the centre line it can reach, agility 0
const OPP_REACH_WIDTH_GAIN := 4.0    # extra at agility 1
const OPP_HIT_RADIUS := 0.8          # at swing time the ball must be this close to the planned spot
const OPP_TRAVEL_COUNTS := true      # true = it must also get its bat there in time (bat speed matters)
const OPP_WAIT_BEHIND_TABLE := 1.0   # it waits this far behind its table end at positioning 0
const OPP_WAIT_JITTER_LOW := 0.2     # random sideways offset of the waiting spot, smallest
const OPP_WAIT_JITTER_HIGH := 0.5    # same, largest
const OPP_GLIDE_SHARE_LOW := 0.5     # it glides back at this share of its bat speed, slowest
const OPP_GLIDE_SHARE_HIGH := 0.7    # same, fastest
const OPP_GLIDE_MIN_TIME := 0.4      # the glide never takes less than this
const OPP_GIVEUP_CHECK := 0.05       # seconds between "is this ball lost?" checks
const OPP_GIVEUP_WIDE_LOW := 4.0     # gives up on balls wider than this, agility 0
const OPP_GIVEUP_WIDE_HIGH := 7.0    # same, agility 1
const OPP_GIVEUP_GROW := 0.5         # ball pulling away by more than this per check...
const OPP_GIVEUP_CHECKS := 3         # ...this many checks in a row means it gives up
const OPP_GIVEUP_CHECKS_GOOD := 4    # same for ratings above OPP_GIVEUP_GOOD_RATING
const OPP_GIVEUP_GOOD_RATING := 0.7
const OPP_GIVEUP_DEPTH_LOW := 8.0    # gives up on balls deeper than this, rating 0
const OPP_GIVEUP_DEPTH_HIGH := 13.0  # same, rating 1
const OPP_GIVEUP_LOW_BALL_LOW := 2.5 # gives up on balls lower than this, rating 0
const OPP_GIVEUP_LOW_BALL_HIGH := 1.0  # same, rating 1

# ---------------- Opponent: where it aims ----------------
const OPP_AIM_SIDE_SHARE := 0.9      # side 1 aims at this share of the half width
const OPP_AIM_SIDE_SPIN_CUT := 0.2   # ...less this times its sidespin
const OPP_AIM_NEAR := 1.0            # depth 0 lands this far past the net
const OPP_AIM_DEPTH := 3.1           # depth 1 lands this much deeper
const OPP_AIM_DEPTH_SPIN_CUT := 0.5  # ...less this times its sidespin
const OPP_AIM_MAX_X := 2.25          # aimed shots are never wider than this
const OPP_AIM_MAX_Z := 4.1           # nor deeper than this
# Its returns. side: how far towards a side line (0 = centre, 1 = edge). depth: 0 = short, 1 = deep.
# power: 0 = softest, 1 = hardest (it picks inside the pair by how strong and fresh it is).
# "_by_rating" pairs slide with its rating; "_weak" / "_deft" pairs slide with its touch.
const OPP_RETURNS := {
	"back_at_you": {"power": [0.5, 1.0]},     # to where you hit the ball from
	"deep": {"side": [0.0, 1.0], "depth_by_rating": [0.8, 1.0], "power": [0.5, 1.0]},
	"line": {"power": [0.5, 1.0]},            # straight back down the side the ball came on
	"cross": {"side_by_rating": [0.8, 1.0], "depth": [0.5, 1.0], "power": [0.5, 1.0]},  # to the other side
	"drop": {"side_weak": [0.1, 0.6], "side_deft": [0.3, 1.0], "depth_weak": [0.4, 0.6], "depth_deft": [0.0, 0.1],
		"power_weak": [0.2, 0.4], "power_deft": [0.0, 0.1]},
	"safe": {"side": [0.2, 0.5], "depth": [0.4, 0.7], "power": [0.5, 1.0]},
	"overhead": {"side": [0.0, 1.0], "depth": [0.6, 0.85], "power": [0.2, 0.7]},      # answer to a high bounce
	"net_putaway": {"side": [0.0, 0.6], "depth": [0.35, 0.55], "power": [0.5, 1.0]},  # answer to a pop-up at the net
	"float_back": {"side": [0.0, 1.0], "depth": [0.5, 0.85]},                         # from far behind the table
}
const OPP_FLOAT_MAX_TIME := 2.0      # longest flight of a "float_back" return
# How often it picks each ordinary return (weights):
const OPP_MIX := {"back_at_you": 2.0, "deep": 2.0, "line": 1.0, "cross": 1.0, "drop": 1.0}
const OPP_PATTERN_MIN := 3           # in a "pattern" rally it plays this many back-at-you returns...
const OPP_PATTERN_MAX := 5           # ...up to this many, then one finisher
const OPP_FINISH_LINE_WEIGHT := 5.0  # finisher down the same side: how often
const OPP_FINISH_LINE_POWER := 1.3   # and how hard (above 1 = faster than its normal top speed)
const OPP_FINISH_CROSS_WEIGHT := 1.0 # finisher across the table: how often
const OPP_FINISH_CROSS_POWER := 1.0  # and how hard
const OPP_HIGH_BALL_Y := 4.5         # a bounce rising above this gets put away
const OPP_NEAR_NET := 1.8            # "near the net" means within this of it
const OPP_POPUP_ABOVE_NET := 0.5     # near the net and this far above it gets put away
const OPP_DROP_GAME_CHANCE := 0.6    # chance a low ball near the net starts a run of drop shots
const OPP_DROP_GAME_MIN := 5         # that run lasts this many drops...
const OPP_DROP_GAME_MAX := 9         # ...up to this many
const OPP_LOB_FROM := 7.0            # from further behind the net than this it floats the ball back
const OPP_LOB_POWER_MAX := 0.4       # power of that float at OPP_LOB_POWER_DIST behind the net
const OPP_LOB_POWER_DIST := 13.0
const OPP_SIDESPIN_MIN_TIME := 0.5   # it only adds sidespin with at least this long to prepare,
const OPP_SIDESPIN_MIN_HEIGHT := 0.3 # this far above the table,
const OPP_SIDESPIN_MIN_DEPTH := 2.5  # and this far behind the net
const OPP_SIDESPIN_LOW := 0.3        # sidespin size at sidespin_use 0
const OPP_SIDESPIN_HIGH := 1.0       # sidespin size at sidespin_use 1
const OPP_TOPSPIN_LOW := 0.1         # topspin on its drives at topspin_use 0
const OPP_TOPSPIN_HIGH := 1.0        # same at topspin_use 1

# ---------------- Opponent: how it misses ----------------
const OPP_ERRORS_FROM_SHOT := 3      # focus errors can happen from this shot of a rally on
const OPP_ERROR_CHANCE_LOW_FOCUS := 0.5   # chance per shot to aim off the side, focus 0
const OPP_ERROR_CHANCE_HIGH_FOCUS := 0.2  # same as focus nears 1 (focus exactly 1 never errs)
const OPP_ERROR_SMALL_LOW := 0.1     # a small error lands this far past the table edge...
const OPP_ERROR_SMALL_HIGH := 0.3    # ...up to this far
const OPP_ERROR_BIG_CHANCE_LOW_FOCUS := 0.2   # share of errors that are big, focus 0
const OPP_ERROR_BIG_CHANCE_HIGH_FOCUS := 0.1  # same, focus 1
const OPP_ERROR_BIG_LOW := 0.5       # a big error lands this far past the edge, at full depth...
const OPP_ERROR_BIG_HIGH := 1.0      # ...up to this far
const OPP_READ_FROM_SPIN_READING := 0.25  # skill at reading your sidespin from spin_reading
const OPP_READ_FROM_TOUCH := 0.75    # ...and from touch
const OPP_READ_FOCUS_FLOOR := 0.5    # ...times this at focus 0 (1 at focus 1)
const OPP_READ_SPEED_REF := 18.0     # ball speed that makes your sidespin fully hard to read
const OPP_READ_MIN_SKILL := 0.1      # below this skill it does not even try to correct

# ---------------- Opponent: serves ----------------
const OPP_SERVE_DELAY := 1.2         # pause before the opponent serves
const OPP_SERVE_SPEED_MIN := 10.0    # first-leg speed of its softest serve
const OPP_SERVE_SPEED_MAX_LOW := 20.0   # first-leg top speed at OPP_SERVE_STAT 0
const OPP_SERVE_SPEED_MAX_HIGH := 30.0  # first-leg top speed at OPP_SERVE_STAT 1
const OPP_SERVE_STAT := 0.5          # its serve stat
const OPP_SERVE_BOUNCE_LOW := 3.0    # plain/topspin serves bounce this far from the net on its half...
const OPP_SERVE_BOUNCE_HIGH := 3.8   # ...up to this far
const OPP_SERVE_BACK_BOUNCE_LOW := 1.0  # backspin serves bounce this far from the net...
const OPP_SERVE_BACK_BOUNCE_HIGH := 2.0 # ...up to this far
const OPP_SERVE_LAND_DEPTH := 3.0    # its plain serves are lined up to land about this far past the net
const OPP_SERVE_SIDE_BIAS := 0.7     # chance its wide serves start from the +x side
# Its serves. from: how far off centre it starts (pair = random between). aim: how far off centre it aims
# (below 0 = across to the other side). side_spin: sidespin size is random between
# (sidespin_use + first number) and (sidespin_use + second number). back / top: spin size range.
const OPP_SERVES := {
	"long_plain": {"from": [0.0, 1.0], "aim": [0.0, 0.5]},
	"cross_plain": {"from": [2.0, 2.5], "aim": [-2.0, -1.0]},
	"wide_sidespin": {"from": [2.2, 2.2], "aim": [2.0, 2.0], "side_spin": [-0.2, 0.0]},
	"heavy_backspin": {"from": [2.2, 2.2], "aim": [2.0, 2.0], "back": [1.0, 1.0]},
	"straight_backspin": {"from": [1.0, 2.2], "aim": [1.0, 2.2], "back": [0.5, 1.0]},
	"mixed_spin": {"from": [0.7, 1.5], "aim": [0.5, 1.2], "side_spin": [-0.5, 0.0], "any_y": [-1.0, 1.0]},
	"disguised_spin": {"from": [2.2, 2.2], "aim": [2.0, 2.0], "side_spin": [-0.2, 0.0], "any_y": [-0.8, 0.8],
		"either_way": true},
}

# ---------------- Opponent: steering who wins ----------------
const OPP_STEER_MODE := "default"    # "default", "training", "leans_to_win", "leans_to_lose", "should_win", "should_lose"
const OPP_STEER_GAIN := 0.5          # how much the steering moves focus, power and reactions
const OPP_STEER_POSITION_GAIN := 0.5 # how much it moves positioning
const OPP_STEER_TRAINING := -0.3     # "training": it always plays this much below itself
const OPP_READS_BACKSPIN := true     # true = with a chance equal to its rating it hits flat against your backspin

# ---------------- Opponent: the three levels (keys 1 / 2 / 3) ----------------
# agility: reach.  positioning: how much it waits where you usually hit.  touch: drop shots and reading spin.
# focus: fewer wide errors.  spin_reading: reading your sidespin.  power: ball speed.  rating: overall cleverness.
# reactions: how soon it starts its swing.  sidespin_use / topspin_use: how much spin it puts on.
# speed: bat speed.  stamina: how slowly it tires.  pace: multiplies all its ball speeds.
# pattern_share: share of rallies played as "back at you, then a finisher".
# serve_attack: 0 = none, 1 = its first return after serving is a finisher, 2 = its second.
# serves: how often it picks each serve (weights).
const OPP_LEVELS := [
	{
		"name": "Easy",
		"agility": 0.3, "positioning": 0.2, "touch": 0.2, "focus": 0.2, "spin_reading": 0.1,
		"power": 0.1, "rating": 0.2, "reactions": 0.45, "sidespin_use": 0.0, "topspin_use": 0.0,
		"speed": 0.25, "stamina": 0.3, "pace": 0.40, "pattern_share": 0.3, "serve_attack": 0,
		"serves": {"long_plain": 3.0, "cross_plain": 1.0},
	},
	{
		"name": "Medium",
		"agility": 0.5, "positioning": 0.5, "touch": 0.5, "focus": 0.55, "spin_reading": 0.4,
		"power": 0.35, "rating": 0.5, "reactions": 0.62, "sidespin_use": 0.4, "topspin_use": 0.25,
		"speed": 0.5, "stamina": 0.6, "pace": 0.44, "pattern_share": 0.5, "serve_attack": 2,
		"serves": {"long_plain": 2.0, "cross_plain": 1.0, "wide_sidespin": 1.0, "straight_backspin": 1.0},
	},
	{
		"name": "Hard",
		"agility": 0.8, "positioning": 0.8, "touch": 0.85, "focus": 0.9, "spin_reading": 0.8,
		"power": 0.6, "rating": 0.85, "reactions": 0.82, "sidespin_use": 0.8, "topspin_use": 0.5,
		"speed": 0.8, "stamina": 0.85, "pace": 0.48, "pattern_share": 0.6, "serve_attack": 1,
		"serves": {"wide_sidespin": 3.0, "heavy_backspin": 1.0, "straight_backspin": 1.0, "mixed_spin": 1.0,
			"disguised_spin": 1.0, "long_plain": 1.0},
	},
]

# ---------------- Camera ----------------
const CAM_REST_POS := Vector3(0.0, 7.8, -11.0)  # camera rest position
const CAM_LOOK_TARGET := Vector3(0.0, 0.38, 4.0)  # the camera always aims at this point (under the far end of the table)
const CAM_FOV := 50.0                # vertical field of view (table and bat area stay in view at 16:9, also at the biggest camera offset)
const CAM_MODE := "zones"            # "zones" = camera follows the pointer's side of the window; "ball_slide" = follows the opponent's shot. C key swaps in play
# "zones" mode:
const CAM_ZONE_SIDE := 2.0           # feet the camera moves sideways when the pointer is in a side zone
const CAM_ZONE_BACK := 2.0           # feet it also moves back
const CAM_ZONE_ENTER_LEFT := 0.15    # pointer further left than this share of the window width: left zone
const CAM_ZONE_LEAVE_LEFT := 0.55    # ...and it stays in the left zone until the pointer passes this share
const CAM_ZONE_ENTER_RIGHT := 0.85   # pointer further right than this share: right zone
const CAM_ZONE_LEAVE_RIGHT := 0.45   # ...and it stays there until the pointer comes back past this share
const CAM_ZONE_TIME := 0.2           # ease time of the zone move
# "ball_slide" mode:
const CAM_SLIDE_LINE_Z := -9.37      # the opponent's shot line is read where it crosses this z
const CAM_SLIDE_DEFAULT_START := Vector3(0.0, 0.0, 1.5)  # line start used when the strike position is unknown
const CAM_SLIDE_MAX_X := 6.0         # the line's x is limited to this before it is shaped
const CAM_SLIDE_FULL_X := 5.0        # shaping: x * (|x| / this) ^ CAM_SLIDE_EXP (small slides shrink, big ones grow to about 7.9)
const CAM_SLIDE_EXP := 1.5           # shaping curve
const CAM_SLIDE_SPIN_SHIFT := 3.0    # full sidespin moves the slide by this times CAM_AGILITY, towards where the ball breaks after its bounce
const CAM_AGILITY := 0.5             # 0..1: more = quicker slide (1.0 s at 0, 0.5 s at 1) and bigger sidespin shift
const CAM_SLIDE_TIME_SLOW := 1.0     # slide ease time at CAM_AGILITY 0
const CAM_SLIDE_TIME_FAST := 0.5     # slide ease time at CAM_AGILITY 1
const CAM_GRIP := 0.5                # 0..1: more = the slide starts sooner after the opponent's hit
const CAM_SLIDE_DELAY_LOOSE := 0.4   # seconds before the slide starts at CAM_GRIP 0
const CAM_SLIDE_DELAY_TIGHT := 0.0   # same at CAM_GRIP 1
const CAM_SLIDE_RETURN_TIME := 0.6   # ease time back to the middle when not following a shot
# Pull back for fast opponent shots (off by default):
const CAM_PULL_ENABLED := false      # true = fast opponent shots pull the camera back
const CAM_PULL_SPEED_START := 8.0    # opponent shots faster than this pull the camera back
const CAM_PULL_PER_SPEED := 0.35     # feet of pull back per unit of ball speed above that
const CAM_PULL_MAX := 3.0            # most the camera pulls back (keep modest)
const CAM_Z_LIMIT := -26.5           # camera never goes further back than this z
const CAM_PULL_TIME_SLOW := 0.6      # ease time for a small pull back
const CAM_PULL_TIME_FAST := 0.3      # ease time for the biggest pull back
const CAM_RETURN_TIME := 0.45        # ease time coming forward again after the player hits

# ---------------- Screen ----------------
const WINDOW_SCREEN_SHARE := 0.8     # the window opens at this share of the screen height
const POPUP_TIME := 1.3              # seconds the point result stays up
const HARD_LABEL_TIME := 0.7         # seconds the "HARD" label stays up
const SPIN_LABEL_TIME := 1.6         # seconds the spin label of a shot stays up
