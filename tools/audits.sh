#!/bin/bash
# The cloud's test run: only what your change needs, at full speed, four at a time.
#   tools/audits.sh cars traffic      the two "always" tests plus those of the areas you touched
#   tools/audits.sh main              everything, before a batch goes on main (about 5 minutes)
#   tools/audits.sh name_audit ...    just these (areas named beside them count too)
# Areas and what each test guards: tests/audits.tsv. Run it in a copy of the repo, not in your working
# clone: it adds stand-in art (tools/cloud_art.py) and Godot rewrites .import files.
# A test counts as failed when it says FAIL, stops without its PASS line, or hits a script error.
cd "$(dirname "$0")/.." || exit 1
G=${GODOT:-/opt/godot/Godot_v4.8-stable_linux.x86_64}; O=${OUT:-$(mktemp -d /tmp/audits.XXXX)}; mkdir -p "$O"
# A mistyped name must not end as a green run of nothing.
known=" main $(grep -v '^#' tests/audits.tsv | cut -f3 | tr '\n' ' ')"; only=1; [ $# = 0 ] && only=0
for w in "$@"; do
	case "$w" in
		*_audit) [ -f "tests/$w.tscn" ] || { echo "FAIL: no test '$w'"; exit 2; };;
		*) only=0; [[ "$w" != \* && "$known" == *" $w "* ]] || { echo "FAIL: no area '$w'. Areas:$(echo "$known" | tr ' ' '\n' | grep '[a-z]' | sort -u | tr '\n' ' ' | sed 's/^/ /')"; exit 2; };;
	esac
done
# Made again when cloud_art.py is newer than its stand-ins: art added since would be missing.
if [ ! -f .cloud_art.json ] || [ tools/cloud_art.py -nt .cloud_art.json ]; then git checkout -q -- assets; python3 tools/cloud_art.py || exit 1; rm -f .godot/global_script_class_cache.cfg; fi
[ -f .godot/global_script_class_cache.cfg ] || timeout 300 "$G" --headless --path . --import > "$O/import.log" 2>&1
want=" $* "; list=""
# A test nobody put in the list would never run again, and nobody would notice.
for f in tests/*_audit.tscn; do n=$(basename "$f" .tscn); grep -q "^$n	" tests/audits.tsv || { echo "NOT IN tests/audits.tsv: $n (it runs now)"; list="$list $n"; }; done
while IFS=$'\t' read -r n when areas _; do
	case "$n" in \#*|"") continue;; esac
	pick=0
	case "$want" in *" main "*) pick=1;; *" $n "*) pick=1;; esac
	if [ $pick = 0 ] && [ $only = 0 ]; then
		[ "$when" = always ] && pick=1
		[ "$when" = area ] && for a in $areas; do [[ "$want" == *" $a "* ]] && pick=1; done
	fi
	[ $pick = 1 ] && list="$list $n"
done < tests/audits.tsv
one() {
	n=$1; l="$O/$n.log"; h=$(mktemp -d /tmp/audit_home.XXXX); speed="--fixed-fps 60"
	[ "$n" = npc_perf_audit ] && speed=""   # it measures real time
	s=$SECONDS
	HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h XDG_CACHE_HOME=$h timeout 240 "$G" --headless $speed --path . "res://tests/$n.tscn" > "$l" 2>&1; c=$?
	rm -rf "/tmp/${h#/tmp/}"
	if grep -qE "^SKIP $n" "$l"; then r="skipped"; elif [ $c = 0 ] && grep -qE "^PASS $n" "$l" && ! grep -qE "SCRIPT ERROR|Assertion failed" "$l"; then r="pass"; else r="FAIL"; fi
	printf "%-8s %-30s %3ss  %s\n" "$r" "$n" $((SECONDS - s)) "$([ $r = pass ] || grep -hE "Assertion failed|SCRIPT ERROR|^FAIL|^SKIP" "$l" | head -1 | cut -c1-140)"
}
export -f one; export G O
echo "$list" | tr ' ' '\n' | grep . | xargs -P 4 -I{} bash -c 'one {}' | tee "$O/summary.txt"
echo "logs: $O"; ! grep -q "^FAIL" "$O/summary.txt"
