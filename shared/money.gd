class_name Money
extends RefCounted
## How sums are written, everywhere: $2,420.


static func text(sum: int) -> String:
	var digits := str(absi(sum))
	var k := digits.length() - 3
	while k > 0:
		digits = digits.insert(k, ",")
		k -= 3
	return ("-$" if sum < 0 else "$") + digits
