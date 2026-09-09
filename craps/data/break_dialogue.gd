class_name BreakDialogue
extends RefCounted

## Break-time scenes keyed by character. Lines may include optional `choices`.
const SCENES: Dictionary = {
	"Maya": [
		{"speaker": "Maya", "text": "Oh— hang on."},
		{"speaker": "Maya", "text": "Sorry. Tripped on absolutely nothing. Story of my shift."},
		{"speaker": "Maya", "text": "You look like Sterling's been personally offending your soul. Rough table?"},
		{
			"choices": [
				{"text": "He bellows if I breathe wrong.", "affinity": 2, "jump": 4},
				{"text": "Just another day.", "affinity": 1, "jump": 5},
			],
		},
		{"speaker": "Maya", "text": "He treats volume like a superpower. You learn to go quiet inside your own head. Helps.", "next": 6},
		{"speaker": "Maya", "text": "Mm. Stoic. I respect it, even if I don't believe it.", "next": 6},
		{"speaker": "Maya", "text": "There's a quiet edge to good dealing, you know. Not flash. Precision."},
		{"speaker": "Maya", "text": "Most people on this floor are loud. Blunt. You might actually have the sharp kind of steady."},
		{"speaker": "Maya", "text": "...Don't tell Brenda I said something nice. She'll make it a meeting."},
	],
	"Lexi": [
		{"speaker": "Lexi", "text": "Wait, wait— the light in here is actually insane right now."},
		{"speaker": "Lexi", "text": "Could you hold your coffee? Just— yeah. Perfect. Don't move."},
		{"speaker": "Lexi", "text": "Sorry! Habit. Everything's content if you squint hard enough."},
		{
			"choices": [
				{"text": "You're always filming something.", "affinity": 1, "jump": 4},
				{"text": "Need a hand with the tray?", "affinity": 2, "jump": 5},
			],
		},
		{"speaker": "Lexi", "text": "It's a numbers game. Enough followers and maybe I stop feeling like I'm almost there.", "next": 6},
		{"speaker": "Lexi", "text": "That's sweet. I'm fine. Mostly. Long shift, you know?", "next": 6},
		{"speaker": "Lexi", "text": "Sometimes I catch myself doing these... weird little side things for money."},
		{"speaker": "Lexi", "text": "Not the glamorous stuff people assume. More niche. More embarrassing, honestly."},
		{"speaker": "Lexi", "text": "If Maya ever found out she'd die. If you found out you'd probably just nod like a gentleman."},
		{"speaker": "Lexi", "text": "Anyway. Thanks for not making me pose again. Break's almost over— go deal pretty for the cameras."},
	],
	"Elena": [
		{"speaker": "Elena", "text": "Five minutes. That's genuinely all I've got."},
		{"speaker": "Elena", "text": "My daughter's convinced she knows algebra better than the syllabus. We're negotiating."},
		{
			"choices": [
				{"text": "How old is she?", "affinity": 2, "jump": 3},
				{"text": "You always this calm?", "affinity": 1, "jump": 4},
			],
		},
		{"speaker": "Elena", "text": "Fifteen. Old enough to be certain about everything. Young enough to still need me.", "next": 5},
		{"speaker": "Elena", "text": "Calm is what happens when panic doesn't pay the rent.", "next": 5},
		{"speaker": "Elena", "text": "I watched your table earlier. Sterling's a storm, but your hands stayed even."},
		{"speaker": "Elena", "text": "That's not nothing. Out here, steady beats flashy every time."},
		{"speaker": "Elena", "text": "I've got to run. But— good shift. Mean it."},
	],
	"Roxy": [
		{"speaker": "Roxy", "text": "There you are. I was starting to think you liked cards more than people."},
		{"speaker": "Roxy", "text": "Relax. It's a break, not a deposition."},
		{
			"choices": [
				{"text": "What do you want, Roxy?", "affinity": 1, "jump": 3},
				{"text": "Just catching my breath.", "affinity": 2, "jump": 4},
			],
		},
		{"speaker": "Roxy", "text": "Direct. I like that. Mostly I want to see if you're as interesting off the felt.", "next": 5},
		{"speaker": "Roxy", "text": "Breathing's underrated. Take it from someone who never sits still.", "next": 5},
		{"speaker": "Roxy", "text": "I dropped a pen earlier. You leaned down to get it. I was watching."},
		{"speaker": "Roxy", "text": "Don't blush. Or do. I'm not here for promises— just a little heat in the boring bits."},
		{"speaker": "Roxy", "text": "Go deal. I'll be at the desk pretending I work for a living."},
	],
	"Chanel": [
		{"speaker": "Chanel", "text": "Barnaby, leave us. Yes, the suitcase stays. Go glare at a wall."},
		{"speaker": "Chanel", "text": "You. Croupier. Sit. Or stand. I don't care. Just don't be boring."},
		{"speaker": "Chanel", "text": "Sterling's at the table pretending he invented luck. I'd rather watch paint dry."},
		{
			"choices": [
				{"text": "Can I get you anything?", "affinity": 1, "jump": 4},
				{"text": "Mrs. Sterling, you should return to the table.", "affinity": 0, "jump": 5},
			],
		},
		{"speaker": "Chanel", "text": "Champagne exists, darling. Everything else is garnish.", "next": 6},
		{"speaker": "Chanel", "text": "How dutiful. Sterling has staff for that tone. I came here for something less polished.", "next": 6},
		{"speaker": "Chanel", "text": "You place cards like you mean it. Real hands. Not performance."},
		{"speaker": "Chanel", "text": "It's vulgar how refreshing that is. Don't let anyone tell you refinement is the only currency."},
		{"speaker": "Chanel", "text": "Barnaby! We're leaving. I've had enough novelty for one cigarette."},
	],
	"Sterling": [
		{"speaker": "Sterling", "text": "You! Dealer! Don't you wander off— I'm not finished winning."},
		{"speaker": "Sterling", "text": "This house knows my face. They should put it on the wall."},
		{
			"choices": [
				{"text": "Your table is waiting, sir.", "affinity": 0, "jump": 3},
				{"text": "Congratulations on the hot streak.", "affinity": 1, "jump": 4},
			],
		},
		{"speaker": "Sterling", "text": "Waiting? I OWN the wait. You deal when I say deal.", "next": 5},
		{"speaker": "Sterling", "text": "Finally, someone on this floor understands greatness.", "next": 5},
		{"speaker": "Sterling", "text": "Chanel doesn't appreciate effort. Brenda doesn't appreciate swagger. I appreciate both."},
		{"speaker": "Sterling", "text": "Keep the cards coming crisp. I hate sloppy. Hate losers too, but that's most people."},
		{"speaker": "Sterling", "text": "Break's over. Back to my kingdom. Try to look impressed."},
	],
	"Brenda": [
		{"speaker": "Brenda", "text": "Ah! Perfect timing— don't move, I was about to demonstrate something."},
		{"speaker": "Brenda", "text": "—okay, maybe not a full pivot. Neck's being dramatic today."},
		{"speaker": "Brenda", "text": "The energy on your section is really flowing though! Management loves flow."},
		{
			"choices": [
				{"text": "Thanks, Brenda.", "affinity": 1, "jump": 4},
				{"text": "Any actual feedback?", "affinity": 2, "jump": 5},
			],
		},
		{"speaker": "Brenda", "text": "See? Attitude. That's half the battle. The other half is posture. I read a blog.", "next": 6},
		{"speaker": "Brenda", "text": "Honest feedback? Neater card placement. Faster sweeps. More... gymnastic grace.", "next": 6},
		{"speaker": "Brenda", "text": "I nearly had a career in gymnastics, you know. The floor was my canvas."},
		{"speaker": "Brenda", "text": "Anyway. Constructive criticism is a gift. You're welcome. Don't mention the brace to HR."},
	],
}


static func get_scene(character_name: String, day_number: int = 1) -> Array:
	var base: Array = SCENES.get(character_name, [])
	if base.is_empty():
		return [{"speaker": character_name, "text": "..."}]
	if day_number > 1:
		return _append_day_variant(base.duplicate(true), character_name, day_number)
	return base.duplicate(true)


static func _append_day_variant(lines: Array, character_name: String, day_number: int) -> Array:
	lines.append({
		"speaker": character_name,
		"text": "(Day %d) Good to see a familiar face on break." % day_number,
	})
	return lines
