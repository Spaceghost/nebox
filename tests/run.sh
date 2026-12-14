#!/bin/sh
# nebox conformance tests. Each `same` case runs one shell command twice from
# identical fixture directories: once with the host's own utilities, once with
# nebox's applet links first on PATH. stdout, exit status, and the resulting
# directory tree must match. The driver is the host's /bin/sh explicitly, so
# nebox's own sh applet is exercised only where a case invokes `sh`. `expect` cases pin an exact output where the host
# reference is not comparable.
set -u
BIN=$(CDPATH= cd -- "$(dirname -- "$1")" && pwd)/$(basename -- "$1")
W=$(mktemp -d "${TMPDIR:-/tmp}/nebox-test.XXXXXX")
trap 'rm -rf "$W"' EXIT HUP INT TERM
pass=0; fail=0; failed=""

"$BIN" --install -s "$W/bin" || { echo "install failed"; exit 1; }

mkdir -p "$W/fixture/sub/deep" "$W/fixture/empty"
printf 'alpha\nbeta\ngamma\ndelta\nalpha\n' > "$W/fixture/words.txt"
printf '10\n9\n100\n-3\n2.5\n' > "$W/fixture/nums.txt"
printf 'one two  three\n\nfour\tfive\nsix\n' > "$W/fixture/spaces.txt"
printf 'no trailing newline' > "$W/fixture/nonl.txt"
printf 'a:b:c\nd:e:f\nnodelim\n' > "$W/fixture/fields.txt"
printf 'Apple\nbanana\napple\nBanana\ncherry\n' > "$W/fixture/case.txt"
head -c 200000 /dev/urandom > "$W/fixture/big.bin"
head -c 65535 /dev/zero | tr '\000' '\012' > "$W/fixture/dense-lines.txt"
printf 'x\n' >> "$W/fixture/dense-lines.txt"
printf 'deep file\n' > "$W/fixture/sub/deep/file"
ln -s words.txt "$W/fixture/link"
: > "$W/fixture/zero"
chmod 640 "$W/fixture/zero"

snapshot() {
  (cd "$1" && find . -mindepth 1 | LC_ALL=C sort | while read -r p; do
    if [ -L "$p" ]; then printf 'L %s -> %s\n' "$p" "$(readlink "$p")"
    elif [ -d "$p" ]; then printf 'D %s %s\n' "$p" "$(stat -c %a "$p")"
    else printf 'F %s %s %s\n' "$p" "$(stat -c %a "$p")" "$(cksum < "$p")"; fi
  done)
}

run_in() { # dir path-prefix command
  rm -rf "$1"; cp -a "$W/fixture" "$1"
  (cd "$1" && LC_ALL=C PATH="$2$PATH" timeout 20 /bin/sh -c "$3" 2>"$1.err"; echo "exit=$?") > "$1.out"
}

# Reference implementations that are not the host's default go in $W/refbin
# (tests/awk.sh puts a `gawk --posix` wrapper there); REFPATH prefixes the
# reference run's PATH.
REFPATH=""

same() { # name command
  name=$1; cmd=$2
  run_in "$W/ref" "$REFPATH" "$cmd"
  run_in "$W/got" "$W/bin:" "$cmd"
  if cmp -s "$W/ref.out" "$W/got.out" && [ "$(snapshot "$W/ref")" = "$(snapshot "$W/got")" ]; then
    pass=$((pass+1))
  else
    fail=$((fail+1)); failed="$failed $name"
    echo "FAIL $name: $cmd"
    diff -u "$W/ref.out" "$W/got.out" | sed 's/^/  /' | head -20
    snapshot "$W/ref" > "$W/ref.snap"; snapshot "$W/got" > "$W/got.snap"
    diff -u "$W/ref.snap" "$W/got.snap" | sed 's/^/  /' | head -20
    [ -s "$W/got.err" ] && sed 's/^/  stderr: /' "$W/got.err" | head -5
  fi
}

expect() { # name expected-stdout command
  name=$1; want=$2; cmd=$3
  run_in "$W/got" "$W/bin:" "$cmd"
  got=$(cat "$W/got.out")
  if [ "$got" = "$want" ]; then pass=$((pass+1)); else
    fail=$((fail+1)); failed="$failed $name"
    printf 'FAIL %s: %s\n  want: %s\n  got:  %s\n' "$name" "$cmd" "$want" "$got"
    [ -s "$W/got.err" ] && sed 's/^/  stderr: /' "$W/got.err" | head -5
  fi
}

if python3 "$(dirname -- "$0")/ttysize_random.py" "$BIN" "$W/bin"; then
  pass=$((pass+1))
else
  fail=$((fail+1)); failed="$failed ttysize-random"
fi

if python3 "$(dirname -- "$0")/stream_applets.py" "$BIN" "$W/bin"; then
  pass=$((pass+1))
else
  fail=$((fail+1)); failed="$failed stream-applets"
fi

# echo / printf
same echo-plain 'echo hello world'
same echo-n 'echo -n hi; echo'
same echo-e 'echo -e "a\tb\nc\\\\d"'
same echo-empty 'echo'
same printf-basic 'printf "%s=%d\n" x 42 y 7'
same printf-width 'printf "[%5s][%-5s][%05d][%x][%o][%c]\n" ab cd 42 255 8 hello'
same printf-escape 'printf "a\tb\\\\n\n"'
same printf-percent 'printf "100%%\n"'
same printf-float 'printf "%e|%g|%.1f|%E|%G|%F|%08.3f|%-8.2e|\n" 12345.678 0.0001 2.25 1.5 2e10 3 3.14159 -42; printf "%f\n" 1x; echo st=$?'
same printf-b 'printf "%b|%5b|%-4b|\n" "a\tb\0101" x y; printf "%b\n" "x\cy" z; echo after'
# cat / head / tail
same cat-file 'cat words.txt'
same cat-stdin 'cat < words.txt'
same cat-multi 'cat words.txt nonl.txt words.txt'
same cat-n 'cat -n spaces.txt'
same cat-b 'cat -b spaces.txt'
same cat-missing 'cat nope.txt'
same cat-big 'cat big.bin | cksum'
same cat-append-fallback 'printf start > out; cat big.bin nonl.txt big.bin >>out; cksum out'
same cat-write-error 'cat big.bin >/dev/full; echo $?'
same head-default 'seq 1 20 | head'
same head-n 'head -n 2 words.txt'
same head-legacy 'head -3 words.txt'
same head-neg 'head -n -2 words.txt'
same head-c 'head -c 7 words.txt'
same head-multi 'head -n 1 words.txt nums.txt'
same tail-default 'seq 1 20 | tail'
same tail-n 'tail -n 2 words.txt'
same tail-plus 'tail -n +3 words.txt'
same tail-c 'tail -c 6 words.txt'
same tail-nonl 'tail -n 1 nonl.txt'
same tail-multi 'tail -n 1 words.txt nums.txt'
# wc
same wc-default 'wc words.txt'
same wc-l 'wc -l < words.txt'
same wc-l-block 'wc -l dense-lines.txt; wc -l < dense-lines.txt'
same wc-multi 'wc -l -w words.txt spaces.txt nonl.txt'
same wc-c 'wc -c big.bin'
same wc-L 'wc -L spaces.txt'
# sort / uniq
same sort-plain 'sort words.txt'
same sort-r 'sort -r words.txt'
same sort-n 'sort -n nums.txt'
same sort-nr 'sort -nr nums.txt'
same sort-u 'sort -u words.txt'
same sort-f 'sort -f case.txt'
same sort-o 'sort -o out.txt words.txt; cat out.txt'
same sort-stdin 'printf "b\na\n" | sort'
same sort-k2 'printf "x b z\ny b a\nz a q\n" | sort -k2'
same sort-k2-2 'printf "x b z\ny b a\nz a q\n" | sort -k2,2'
same sort-k-n 'printf "a 10\nb 9\nc 100\nd -1\n" | sort -k2n; printf "a 10\nb 9\nc 100\n" | sort -k2,2n'
same sort-k-r 'printf "a 2\nb 1\nc 1\n" | sort -k2,2r; printf "a 2\nb 1\nc 1\n" | sort -r -k2,2'
same sort-k-multi 'printf "a 2 x\nb 1 y\na 1 z\nb 10 w\n" | sort -k1,1 -k2n; printf "a 2 x\nb 1 y\na 1 z\n" | sort -k2,2n -k1,1r'
same sort-k-char 'printf "abc\nabd\naba\nab\n" | sort -k1.3,1.3; printf "xa12\nxb3\nxc7\n" | sort -k1.3n'
same sort-k-inherit 'printf "1 b\n2 a\n10 c\n" | sort -n -k2r; printf "1 b\n2 a\n10 c\n" | sort -n -k2; printf "1 b\n2 a\n10 c\n" | sort -n -k1,1 -k2'
same sort-t 'sort -t: -k2 fields.txt; sort -t: -k3,3 fields.txt; sort -t: -k1,1 fields.txt; printf "a:bc:zz\na:bd:aa\na:bc:yy\n" | sort -t: -k2,2.10'
same sort-t-nul 'printf "a\0b\nc\0a\n" | sort -t "\\0" -k2 | tr "\0" "_"'
same sort-t-bad 'sort -t ab words.txt; echo $?; sort -t "" words.txt; echo $?'
same sort-b 'printf "  b\n a\nc\n" | sort -b; printf "  b\n a\nc\n" | sort; printf "x  b\nx a\n" | sort -b -k2; printf "x  b\nx a\n" | sort -k2'
same sort-k-b 'printf "x   b\nx  a\n" | sort -k2b; printf "x  b\nx a\n" | sort -k2,2.1b; printf "x  b\nx a\n" | sort -k2,2.1'
same sort-s 'printf "b 1\na 1\nc 0\n" | sort -s -k2,2; printf "b 1\na 1\nc 0\n" | sort -k2,2; printf "b\na\n" | sort -s'
same sort-c 'sort -c words.txt; echo $?; sort words.txt > s; sort -c s; echo $?; printf "a 1\nb 2\n" | sort -c -k2n; echo $?; : > e; sort -c e; echo $?'
same sort-C 'sort -C words.txt; echo $?; seq 3 | sort -C; echo $?'
same sort-cu 'printf "a\na\n" | sort -cu; echo $?; printf "a\nb\n" | sort -cu; echo $?; printf "a 1\nb 1\n" | sort -cu -k2,2; echo $?'
same sort-c-bad 'sort -c -o x words.txt; echo $?; sort -c words.txt nums.txt; echo $?'
same sort-d 'printf "a-c\nab\na c\nA_b\n" | sort -d; printf "x a-c\ny ab\n" | sort -k2d'
same sort-i 'printf "a\001c\nab\n" | sort -i | od -c; printf "x a\001c\ny ab\n" | sort -k2i | od -c; printf "a\001c\nab\n" | sort -di | od -c'
same sort-m 'printf "a\nc\ne\n" > a; printf "b\nd\n" > b; sort -m a b; printf "a\nc\nb\n" > a; sort -m a b; printf "2\n10\n" > a; printf "3\n" > b; sort -mn a b; sort -mnr a b'
same sort-mu 'printf "a\nb\nb\n" > a; printf "b\nd\n" > b; sort -mu a b; printf "a 1\nb 2\n" > a; printf "c 1\n" > b; sort -mu -k2,2 a b; sort -m -s -k2,2 a b'
same sort-z 'printf "b\0a\0" | sort -z | tr "\0" "\n"; printf "b\na\0a\0" | sort -z | od -c; printf "b\0a" | sort -z | od -c; printf "x 2\0y 1\0" | sort -z -k2n | tr "\0" "\n"'
same sort-V 'printf "a.txt\na01.txt\na1.tar.gz\n.hidden\n..\n.\nfoo~\nfoo\nfoo1\nfoo01\nfoo-1\nfoo_1\nFoo\n1.10\n1.9\n1.9.1\nabc.d1e\n\n2a\n10a\n" | sort -V; printf "x 1.10\ny 1.9\n" | sort -k2V'
same sort-h 'printf "1K\n1k\n2000\n1M\n1.5K\n-1K\n0\n1Ki\n1T\n1E\n1Z\n1Y\n1P\n1G\n3\n0K\nabc\n-2M\n" | sort -h; printf "x 1K\ny 900\n" | sort -k2h'
same sort-hr 'printf "1K\n2000\n1M\n" | sort -hr; printf "1K\n2000\n1M\n" | sort -h -u'
same sort-u-key 'printf "01 x\n1 y\n2 z\n" | sort -nu; printf "01 x\n1 y\n" | sort -n -k1,1 -u; printf "a 1\nb 1\nc 2\n" | sort -u -k2,2; printf "a 1\nb 1\n" | sort -u -s -k2,2'
same sort-fu 'sort -fu case.txt; printf "_\na\nA\n[\n" | sort -f; printf "x _\ny a\n" | sort -k2f'
same sort-n-edge 'printf "+5\n3\nabc\n-2\n0\n 7\n-0\n.5\n1e3\n-.5\n0.50\n00\n-\n" | sort -n; printf "12345678901234567890\n2345678901234567890\n12345678901234567891\n" | sort -n'
# GNU references also have C.UTF-8 installed in the test container.
expect cut-utf8-characters 'é|界
exit=0' 'printf "aéz界\n" | LC_ALL=C.UTF-8 cut -c 2,4 --output-delimiter="|"'
expect cut-utf8-buffer-edge '界
exit=0' 'head -c 65535 /dev/zero | tr "\\000" x > long; printf "界\n" >> long; LC_ALL=C.UTF-8 cut -c 65536 long'
expect uniq-utf8-fold 'Élan
exit=0' 'printf "Élan\nélan\n" | LC_ALL=C.UTF-8 uniq -i'
expect uniq-utf8-width 'éx
exit=0' 'printf "éx\néy\n" | LC_ALL=C.UTF-8 uniq -w 1'
expect uniq-utf8-skip 'élan
exit=0' 'printf "élan\n世lan\n" | LC_ALL=C.UTF-8 uniq -s 1'
expect join-utf8-fold 'É one two
exit=0' 'printf "É one\n" > left; printf "é two\n" > right; LC_ALL=C.UTF-8 join -i left right'
expect expr-utf8-characters '3
2
世
2
exit=0' 'export LC_ALL=C.UTF-8; expr length "a世é"; expr index "a世é" "é世"; expr substr "a世é" 2 1; expr "é世" : ".."'
expect sh-utf8-ifs '2:a:b
aéb
a:b
aéb:c
exit=0' 'LC_ALL=C.UTF-8 sh -c '"'"'IFS=é; value=aéb; set -- $value; printf "%d:%s:%s\n" "$#" "$1" "$2"; printf "%s\n" "$*"; read x y <<EOF
aéb
EOF
printf "%s:%s\n" "$x" "$y"; read x y <<EOF
a\ébéc
EOF
printf "%s:%s\n" "$x" "$y"'"'"''
same diff-minimal-horizon 'printf "z\na\nb\nb\nc\nz\n" > a; printf "z\nb\nb\na\nc\nz\n" > b; diff --minimal --horizon-lines=2 a b; diff -d -u --label a --label b a b'
same diff-speed-large 'awk "BEGIN { for(i=1;i<=24000;i++) print i }" > a; awk "BEGIN { for(i=1;i<=24000;i++) print (i%35==1 && i<24000 ? i+1 : i%35==2 ? i-1 : i) }" > b; diff --speed-large-files -u --label a --label b a b | cksum'
expect tool-information 'Usage: diff [OPTION]... FILES
patch (nebox) after GNU patch 2.7.6
Usage: tr [OPTION]... STRING1 [STRING2]
exit=0' 'diff --help | head -n1; patch --version; tr --help'
same diff-tab-equivalence 'printf "a\tz\nabc\b\tz\nx\ry\tz\n" > a; printf "a       z\nabc\b      z\nx\ry       z\n" > b; diff -E a b; diff -EZ a b; printf "a\tz\n" > a; printf "a   z\n" > b; diff --tabsize=4 --ignore-tab-expansion a b'
same diff-comparison-list 'cp words.txt a; cp words.txt b; cp spaces.txt c; diff -q --from-file=a b c; diff -q --to-file=a b c; diff --from-file=a; diff --from-file=a --to-file=b c; diff -qs --from-file=- b c < a'
same diff-suppress-empty 'printf "\nchange\n\n" > a; printf "insert\n\n" > b; diff --suppress-blank-empty --label old --label new -u a b; diff --suppress-blank-empty --label old --label new -c a b; diff --suppress-blank-empty -T a b'
same diff-starting-file 'mkdir -p a/part b/part; printf "old\n" > a/aa; printf "new\n" > b/aa; cp a/aa a/part/aa; cp b/aa b/part/aa; diff -qr -S part a b'
same diff-color 'diff --color=always words.txt spaces.txt; diff --color=always -u --label left --label right words.txt nonl.txt; diff --color=always -c --label left --label right words.txt spaces.txt; diff --color=always -y words.txt spaces.txt'
same diff-palette 'diff --color=always --palette=hd=31:ad=34:de=35:ln=33 -u --label a --label b words.txt spaces.txt; diff --color=always --palette=bad words.txt spaces.txt; diff --color words.txt spaces.txt; diff --color=invalid words.txt spaces.txt'
same diff-strip-cr 'printf "same\r\nold\r\n" > a; printf "same\nnew\n" > b; diff --strip-trailing-cr -u --label a --label b a b'
same diff-ignore-trailing-space 'printf "same  \nold \t\n" > a; printf "same\nnew\n" > b; diff -Z a b'
same diff-no-dereference 'ln -s nowhere a; ln -s nowhere b; ln -s elsewhere c; diff --no-dereference -s a b; diff --no-dereference a c'
expect coreutils-information 'Usage: cat [OPTION]... [FILE]...
pwd (nebox) after GNU coreutils 9.1
Usage: uname [OPTION]...
exit=0' 'cat --help; env pwd --version; uname --help'
same diff-paginate 'mkdir left right; seq 1 72 > left/a; seq 73 144 > right/a; touch left/only; diff --paginate left right | sed "s/^[0-9][0-9-]* [0-9][0-9:]* /DATE /"; diff -lq left/a right/a'
same diff-tab-output 'printf "a\t1\n\ncommon\n" > a; printf "b\t2\ntext\ncommon\n" > b; for opts in -t -T -tT -uT -cT -nt -et; do diff "$opts" --label a --label b a b; done'
expect ls-help-version 'Usage: ls [OPTION]... [FILE]...
dir (nebox) after GNU coreutils 9.1
vdir (nebox) after GNU coreutils 9.1
exit=0' 'ls --help | head -n 1; dir --version; vdir --version'
expect seq-help-version 'Usage: seq [OPTION]... LAST
seq (nebox) after GNU coreutils 9.1
exit=0' 'seq --help | head -n 1; seq --version'
same tac-regex-negated-newline 'printf "a\nb" | tac -r -s "[^a-z]"'
same locale-utf8-wc 'printf "é 世é\n" | LC_ALL=C.UTF-8 wc -cmwL'
same locale-utf8-grep 'printf "élan\n日本語\nfoo\n" | LC_ALL=C.UTF-8 grep -Eio "ÉL[[:alpha:]]+|^...$"'
same locale-utf8-grep-fixed 'printf "élan\npréélan\n" | LC_ALL=C.UTF-8 grep -Fiwo ÉLAN'
same locale-utf8-sed 'printf "élan\n" | LC_ALL=C.UTF-8 sed "s/^./X/; s/[éÉ]/Y/g"'
expect locale-utf8-diff 'exit=0' 'printf "Été\n" > upper; printf "été\n" > lower; LC_ALL=C.UTF-8 diff -i upper lower'
same locale-utf8-awk 'printf "aéébé" | LC_ALL=C.UTF-8 gawk '"'"'BEGIN {RS="é+"} { print length($0), toupper($0), RT }'"'"' > reference; printf "aéébé" | LC_ALL=C.UTF-8 awk '"'"'BEGIN {RS="é+"} { print length($0), toupper($0), RT }'"'"' > actual; diff reference actual'
expect locale-utf8-shell '2
z
class
exit=0' 'LC_ALL=C.UTF-8 sh -c '"'"'x=éz; echo "${#x}"; echo "${x#?}"; case é in [[:alpha:]]) echo class;; esac'"'"''
# GNU 3.8 diff and the GNU versions in Debian 12 use bytes in these paths.
expect locale-utf8-regex-empty '_é_世_
_é_世_
exit=0' 'printf "é世\n" | LC_ALL=C.UTF-8 sed "s/x*/_/g"; LC_ALL=C.UTF-8 awk '"'"'BEGIN { s="é世"; gsub(/x*/, "_", s); print s }'"'"''
same locale-utf8-rev 'printf "é世\ná\n" | LC_ALL=C.UTF-8 rev'
same locale-utf8-ls 'mkdir unicode; touch unicode/é unicode/日本語 unicode/apple unicode/abcdef; LC_ALL=C.UTF-8 ls -C -w 20 unicode'
expect locale-german-sort 'a
ä
z
exit=0' 'printf "z\nä\na\n" | LC_ALL=de_DE.UTF-8 sort'
expect sort-debug-locale 'sort: text ordering performed using ‘C.UTF-8’ sorting rules
x
_
exit=0' 'printf "x\n" | LC_ALL=C.UTF-8 sort --debug 2>&1'
same sort-compressed-runs 'mkdir scratch; printf "#!/bin/sh\necho \"\${1:-encode}\" >> filter.log\nexec gzip \"\$@\"\n" > filter; chmod +x filter; seq 12000 | sort -S 16K --parallel=1 -T scratch --compress-program=./filter > sorted && grep -q "^encode$" filter.log && grep -q -- "^-d$" filter.log && rm filter.log && cksum sorted'
same sort-external-stable 'mkdir scratch; seq 12000 | awk "{ print \$1 % 11, \$1 }" > numbers; sort --parallel=3 -S 16K -T scratch -s -k1,1n -o numbers numbers; cksum numbers'
same sort-external-unique-zero 'mkdir scratch; seq 12000 | awk "{ printf \"%d %s%c\", \$1 % 173, \$1, 0 }" | sort -z -S 16K --parallel=2 -T scratch -u -k1,1n | cksum'
same sort-external-merge-output 'mkdir scratch; printf "a\nc\n" > a; printf "b\nd\n" > b; printf "c\ne\n" > c; sort -m --batch-size=2 -T scratch -o c a b c; cat c'
same sort-o-input 'sort -o words.txt words.txt; cat words.txt; sort -n -o nums.txt nums.txt; cat nums.txt'
same sort-empty ': > e; sort e | wc -c; sort < e | wc -c; sort -u e | wc -c'
same sort-nonl 'sort nonl.txt | od -c; printf "b\na" | sort | od -c; printf "b\na" | sort -o out; od -c out'
same sort-multi 'sort words.txt case.txt nums.txt; sort -u words.txt words.txt'
same sort-dash 'cat words.txt | sort - nums.txt; cat case.txt | sort words.txt -'
same sort-missing 'sort words.txt nope.txt; echo $?; sort -c nope.txt; echo $?'
same sort-k-bad 'sort -k0 words.txt; echo $?; sort -k1x words.txt; echo $?; sort -k1.0 words.txt; echo $?; sort -k1,0 words.txt; echo $?; sort -k words.txt; echo $?; sort -kx words.txt; echo $?'
same sort-incompat 'sort -nV words.txt; echo $?; sort -k1nh words.txt; echo $?'
same uniq-plain 'sort words.txt | uniq'
same uniq-c 'sort words.txt | uniq -c'
same uniq-d 'sort words.txt | uniq -d'
same uniq-u 'sort words.txt | uniq -u'
same uniq-i 'printf "a\nA\nb\n" | uniq -i'
# Multicall dispatch and installed names select the same native implementations.
expect egrep-mode 'alpha
beta
exit=0' 'printf "alpha\nbeta\ngamma\n" | egrep "^(alpha|beta)$"'
expect fgrep-mode 'a.b
exit=0' 'printf "axb\na.b\n" | fgrep a.b'
expect egrep-dispatch 'beta
exit=0' "printf 'a\nbeta\n' | '$BIN' egrep '^(beta|gamma)$'"
expect fgrep-dispatch 'exit=1' "printf 'axb\n' | '$BIN' fgrep 'a.b'"
expect egrep-fixed 'a.b
exit=0' 'printf "axb\na.b\n" | egrep -F a.b'
expect fgrep-fixed-with-E 'a.b
exit=0' 'printf "axb\na.b\n" | fgrep -E a.b'
expect clear-bytes '1b5b481b5b4a
exit=0' "clear | od -An -tx1 | tr -d ' \n'; echo"
expect clear-dispatch '1b5b481b5b4a
exit=0' "'$BIN' clear | od -An -tx1 | tr -d ' \n'; echo"

# grep (fixed strings)
same grep-plain 'grep alpha words.txt'
same grep-fixed-across-read 'head -c 98301 /dev/zero | tr "\000" x >long; printf "NEEDLE\n" >>long; grep -Fbo NEEDLE long'
same grep-i 'grep -i APPLE case.txt'
same grep-v 'grep -v a words.txt'
same grep-n 'grep -n a words.txt'
same grep-c 'grep -c a words.txt'
same grep-l 'grep -l alpha words.txt nums.txt case.txt'
same grep-multi 'grep a words.txt case.txt'
same grep-h 'grep -h a words.txt case.txt'
same grep-q 'grep -q zzz words.txt; echo $?'
same grep-w 'printf "cat\ncatalog\nthe cat sat\n" | grep -w cat'
same grep-x 'grep -x beta words.txt'
same grep-nomatch 'grep zzz words.txt; echo $?'
same grep-F 'printf "a.c\nabc\n" | grep -F a.c'
# tr / cut / rev / nl
same tr-upper 'echo hello | tr a-z A-Z'
same tr-d 'echo hello world | tr -d lo'
same tr-s 'echo "aaabbbccc  d" | tr -s "abc "'
same tr-c 'echo "ab1cd2" | tr -c 0-9 x'
same tr-esc 'printf "a b\n" | tr " " "\\n"'
same cut-f 'cut -d: -f2 fields.txt'
same cut-f-range 'cut -d: -f1,3 fields.txt'
same cut-f-open 'cut -d: -f2- fields.txt'
same cut-s 'cut -d: -s -f1 fields.txt'
same cut-c 'cut -c2-4 words.txt'
same cut-c-list 'cut -c1,5 words.txt'
same rev-plain 'rev words.txt'
same rev-nonl 'rev nonl.txt'
same nl-default 'nl spaces.txt'
same nl-ba 'nl -ba spaces.txt'
# seq / yes
same seq-1 'seq 5'
same seq-2 'seq 3 6'
same seq-3 'seq 10 -3 1'
same seq-w 'seq -w 8 12'
same seq-s 'seq -s, 1 4'
same seq-neg 'seq -2 2'
same yes-head 'yes | head -n 3'
same yes-arg 'yes hello | head -n 2'
# tee
same tee-plain 'echo data | tee t1.txt t2.txt'
same tee-a 'echo one > t.txt; echo two | tee -a t.txt; cat t.txt'
# paths
same basename-1 'basename /usr/lib/libc.so.6'
same basename-suffix 'basename /a/b/file.txt .txt'
same basename-slash 'basename /a/b/'
same basename-root 'basename /'
same basename-a 'basename -a /x/y /z'
same basename-s 'basename -s .c a.c b.c'
same dirname-1 'dirname /usr/lib/libc.so.6'
same dirname-2 'dirname file'
same dirname-3 'dirname /a/b/'
same dirname-4 'dirname /'
same dirname-5 'dirname a/b'
same dirname-multi 'dirname /a/b /c'
same pwd-plain 'cd sub && pwd | sed "s|.*/||"'
same readlink-1 'readlink link'
same readlink-f 'readlink -f link | sed "s|.*/||"'
same readlink-fail 'readlink words.txt; echo $?'
# ls
same ls-1 'ls -1'
same ls-a 'ls -a sub'
same ls-sub 'ls sub'
same ls-d 'ls -d sub'
same ls-multi 'ls -1 sub empty'
same ls-R 'ls -R sub'
same ls-F 'ls -F'
same ls-missing 'ls nope; echo $?'
same ls-file 'ls words.txt'
# mkdir / rmdir / rm / touch
same mkdir-1 'mkdir newdir'
same mkdir-p 'mkdir -p a/b/c/d'
same mkdir-m 'mkdir -m 700 secret'
same mkdir-exists 'mkdir sub; echo $?'
same rmdir-1 'rmdir empty'
same rmdir-p 'mkdir -p x/y/z && rmdir -p x/y/z'
same rmdir-notempty 'rmdir sub; echo $?'
same rm-1 'rm words.txt'
same rm-r 'rm -r sub'
same rm-f 'rm -f nope; echo $?'
same rm-missing 'rm nope; echo $?'
same rm-dir 'rm sub; echo $?'
same rm-link 'rm link'
same touch-new 'touch newfile; ls newfile'
same touch-c 'touch -c nope; ls'
# cp / mv / ln
same cp-1 'cp words.txt copy.txt'
same cp-into 'cp words.txt sub; ls sub'
same cp-r 'cp -r sub clone'
same cp-multi 'cp words.txt nums.txt empty'
same cp-p 'cp -p zero zero2'
same cp-dir-nor 'cp sub x; echo $?'
same cp-missing 'cp nope x; echo $?'
same mv-1 'mv words.txt moved.txt'
same mv-into 'mv words.txt sub'
same mv-dir 'mv sub renamed'
same mv-missing 'mv nope x; echo $?'
same ln-s 'ln -s words.txt sl'
same ln-hard 'ln words.txt hl'
same ln-into 'ln -s ../words.txt sub'
same ln-f 'ln -sf nums.txt link'
# chmod
same chmod-octal 'chmod 600 words.txt'
same chmod-plus 'chmod +x words.txt'
same chmod-ugo 'chmod u-w,go+w words.txt'
same chmod-eq 'chmod o=r words.txt'
same chmod-R 'chmod -R g-r sub'
same chmod-missing 'chmod 644 nope; echo $?'
# test / [
same test-e 'test -e words.txt; echo $?'
same test-f 'test -f sub; echo $?'
same test-d '[ -d sub ]; echo $?'
same test-s 'test -s zero; echo $?'
same test-L 'test -L link; echo $?'
same test-z 'test -z ""; echo $?'
same test-n 'test -n ""; echo $?'
same test-eq 'test 3 -eq 3; echo $?'
same test-lt 'test 3 -lt 2; echo $?'
same test-str '[ abc = abc ]; echo $?'
same test-ne '[ abc != abc ]; echo $?'
same test-not '[ ! -e nope ]; echo $?'
same test-a '[ -e words.txt -a -d sub ]; echo $?'
same test-o '[ -e nope -o -d sub ]; echo $?'
same test-empty 'test; echo $?'
same test-one 'test x; echo $?'
same test-bad-int 'test a -eq 1; echo $?'
# env / printenv / which / true / false / id / uname / hostname / nproc
same true 'true; echo $?'
same false 'false; echo $?'
same env-var 'env FOO=bar sh -c "echo \$FOO"'
same env-list 'env -i A=1 B=2 env | sort'
same env-u 'FOO=1 env -u FOO sh -c "echo [\$FOO]"'
same printenv-1 'FOO=bar printenv FOO'
same printenv-missing 'printenv NEBOX_NOPE; echo $?'
same which-sh 'which sh | sed "s,.*/,,"'
same which-missing 'which nebox-nope-cmd; echo $?'
same id-u 'id -u'
same id-g 'id -g'
same uname-s 'uname -s'
same uname-m 'uname -m'
same uname-r 'uname -r'
same uname-n 'uname -n'
if printf 'ab\n' | "$BIN" grep -Pq '(?<=a)b' 2>/dev/null; then
  same grep-perl-lookarounds 'printf "a:123 x:4\na:56z\n" | grep -Pon "(?<=a:)\d+(?![0-9z])"; printf "abcb abc abc_\n" | grep -Pow "abc"; printf "x12\n12\n" | grep -Px "[0-9]+"'
  same grep-perl-captures 'printf "cat cat\ncat dog\nfoo=42 bar=7\n" | grep -P "(\w+) \1"; printf "foo=42 bar=7\n" | grep -Po "\w+=\K\d+"'
  same grep-perl-utf8 'printf "Élan élan\n123٤５\n" | LC_ALL=C.UTF-8 grep -Poi "élan|\p{Mn}|\d+"'
  same grep-perl-nul-records 'printf "a\n2\000a\n4\000no\000" | grep -Pzo "(?s)a.\d" | od -An -tx1'
fi
same catalog-chroot-options 'chroot --skip-chdir nosuch /bin/pwd; echo $?; chroot; echo $?; chroot nosuch /bin/pwd'
if [ "$(id -u)" = 0 ]; then
  same catalog-chroot '/usr/bin/test "$(chroot --skip-chdir / /bin/pwd)" = "$PWD"; chroot --userspec=65534:65534 --groups=7,8 / /usr/bin/id; chroot / missing-nebox-command'
fi
same catalog-dircolors-default 'dircolors -p; TERM=xterm-256color dircolors -b; TERM=unknown COLORTERM= dircolors -b'
same catalog-dircolors-input 'printf "%s\n" "NORMAL 00" "TERM unknown" "TERM xterm*" "DIR 01;34" ".c 31" "*.a:b=c 32" "TERM vt100" "OFF 7" > colors; TERM=xterm dircolors -b colors; TERM=xterm SHELL=/bin/tcsh dircolors colors; TERM=xterm dircolors --print-ls-colors colors'
same catalog-dircolors-errors 'printf "TERM xterm*\nUNKNOWN 3\n" | TERM=xterm dircolors -b -; echo $?; printf "TERM xterm*\nDIR\n" | TERM=xterm dircolors -b -; echo $?; dircolors -b -p'
python3 - "$W/fixture/session.utmp" <<'PY_UTMP'
import struct
import sys

rows = [
    (2, 0, "~", "", "", ""),
    (1, ord("N") * 256 + ord("3"), "~", "", "", ""),
    (3, 0, "|", "", "", ""),
    (5, 42, "ttyinit", "init", "", ""),
    (6, 43, "ttylogin", "log", "", ""),
    (7, 44, "nebox-fixture", "sess", "alice", "localhost:0"),
    (7, 45, "testmissing", "oth", "long.user.name   ", ":3"),
    (7, 47, "othermissing", "dup", "alice", ""),
    (7, 48, "testmissing", "emp", "", ""),
    (8, 46, "ttydead", "dead", "", ""),
]
with open(sys.argv[1], "wb") as output:
    for kind, pid, line, ident, user, host in rows:
        output.write(struct.pack(
            "<h2xi32s4s32s256shhii40x", kind, pid, line.encode(), ident.encode(),
            user.encode(), host.encode(), 9, 1, 0, 946684800,
        ))
    output.write(b"partial")
PY_UTMP
same catalog-users 'users session.utmp; users nonexistent'
same catalog-who 'who -aH session.utmp; who -H session.utmp; who -q session.utmp; who --lookup -T session.utmp; who -m session.utmp </dev/null; who -q nonexistent'
expect catalog-uptime 'exit=0' 'uptime session.utmp | grep -Eq "^ [0-9]{2}:[0-9]{2}:[0-9]{2}  up .* 3 users,  load average: [0-9]+[.][0-9]{2}, [0-9]+[.][0-9]{2}, [0-9]+[.][0-9]{2}$"'
same catalog-csplit-lines 'csplit -f out -n 3 words.txt 2 '"'"'{1}'"'"'; cat out000 out001 out002; cat words.txt | csplit --suppress-matched -f drop - 2 4; cat drop*'
same catalog-csplit-patterns 'printf '"'"'lead\n--\na\n--\nb\n--\ntrail'"'"' > input; csplit -f pos input '"'"'/^--$/+1'"'"' '"'"'{*}'"'"'; csplit -f neg -b '"'"'part-%02x%%'"'"' input '"'"'/^--$/-1'"'"' '"'"'{*}'"'"'; csplit -zf ignore input '"'"'%^--$%'"'"' '"'"'/^--$/'"'"'; csplit -f clean input '"'"'/never/'"'"'; echo clean=$?; csplit -kf keep input 3 '"'"'/never/'"'"''
same catalog-csplit-edge 'printf '"'"'a\n\nb\n'"'"' > input; csplit -zf empty input '"'"'/^a$/'"'"'; csplit -f same input 1 1; csplit -kf kept input 4; csplit -f eof input 2 '"'"'{*}'"'"'; csplit -f nosave input '"'"'/[/'"'"'; csplit -b '"'"'%s'"'"' input 1'
same catalog-fmt-reflow 'printf '"'"'One initial sentence.  Another complete sentence!  And some (quoted) words.\nNew paragraph line with a single sentence.\n\n    indented words keep their space and wrap nicely\n\twords with tabs show the output spacing\nlast line without a newline'"'"' > paragraph; fmt -24 paragraph; fmt -u -g 21 -w 28 paragraph; fmt --split-only -w 22 paragraph'
same catalog-fmt-layout 'printf '"'"'  A tag followed by paragraph text for testing.\n    second line of text with a larger indentation\n    third line continues the same paragraph\n  final line has the first line indentation\n'"'"' > tagged; fmt -w 22 -c tagged; fmt -w 22 -t tagged; printf '"'"'__ does not match\n# alpha beta gamma; a delta\n#   a second test of a prefix\n#\n  # zeta eta theta\n'"'"' | fmt -p '"'"'# '"'"' -w 18'
same catalog-fmt-options 'fmt -w 2501 words.txt; echo $?; fmt -u -10 words.txt; echo $?; fmt -g100 words.txt; echo $?; fmt --width=10 words.txt absent nonl.txt'
same catalog-pinky 'pinky -lbhp root nebox-no-such-user; pinky -lhp root; pinky -l; echo $?; pinky -q; pinky -qf; pinky -ls nebox-no-such-user'
same catalog-arch 'arch'
same catalog-hostid 'hostid'
same catalog-logname 'logname'
same catalog-fifos 'set -e; umask 077; mkfifo a b; mkfifo -m u=rw,go=r named; mknod -m 640 made p; stat -c "%F %a" a b named made; rm a b named made'
same catalog-nice 'nice; nice -n 4 /bin/sh -c "exec nice"; nice -3 /bin/sh -c "exec nice"'
if python3 "$(dirname -- "$0")/lsmod.py" "$BIN" "$W/bin/lsmod"; then
  pass=$((pass+1))
else
  fail=$((fail+1)); failed="$failed lsmod"
fi
if python3 "$(dirname -- "$0")/pwdx.py" "$BIN" "$W/bin/pwdx"; then
  pass=$((pass+1))
else
  fail=$((fail+1)); failed="$failed pwdx"
fi
same setsid-session 'setsid python3 -c "import os; print(os.getpid() == os.getsid(0) == os.getpgrp())"'
same setsid-arguments 'setsid -- printf "%s|%s\\n" "one arg" -w'
same setsid-wait 'setsid --fork --wait /bin/sh -c "exit 37"'
same setsid-signal 'setsid -fw /bin/sh -c "kill -TERM \\$\\$"'
same setsid-ctty-no-terminal 'setsid --ctty /bin/true </dev/null'
same setsid-missing-command 'setsid'
same setsid-exec-error 'setsid command-that-does-not-exist'
same catalog-nohup 'nohup /bin/sh -c '"'"'kill -HUP $$; echo survived'"'"' < /dev/null; nohup nonexistent-nebox-catalog-command'
same catalog-pathchk 'pathchk good/name; pathchk -p ordinary; pathchk -p abcdefghijklmno; pathchk -P "./-bad"; pathchk --portability ""'
same hostname 'hostname'
if python3 "$(dirname -- "$0")/hostname_compare.py" "$BIN" --transport; then
  pass=$((pass+1))
else
  fail=$((fail+1)); failed="$failed hostname-dns-transport"
fi
same nproc 'nproc'
expect fsync-files 'exit=0' 'fsync words.txt empty && fsync -d words.txt zero'
expect fsync-stdin 'exit=0' 'fsync -d - < words.txt'
expect fsync-pipe 'exit=1' 'echo data | fsync -'
expect fsync-missing 'exit=1' 'fsync words.txt nonexistent zero'
expect fsync-needs-file 'exit=1' 'fsync < words.txt'
expect fsync-multicall 'exit=0' "\"$BIN\" fsync -d words.txt"
expect usleep-multicall 'exit=0' "\"$BIN\" usleep 1"
expect usleep-zero 'exit=0' 'usleep 0 && usleep -- 10'
expect usleep-duration 'exit=0' 'python3 -c "import subprocess, time; start = time.monotonic(); subprocess.run([\"usleep\", \"100000\"], timeout=5, check=True); assert time.monotonic() - start >= 0.1"'
expect usleep-invalid 'exit=1' 'usleep 2ms'
expect usleep-overflow 'exit=1' 'usleep 18446744073709551616'
expect usleep-negative 'exit=1' 'usleep -1'
expect usleep-arity 'exit=1' 'usleep 0 1'
same sleep-0 'sleep 0.1; echo done'
if python3 "$(dirname -- "$0")/pidof.py" "$BIN" "$W/bin/pidof"; then
  pass=$((pass+1))
else
  fail=$((fail+1)); failed="$failed pidof"
fi
same kill-0 'kill -0 $$; echo $?'
same kill-l 'kill -l TERM >/dev/null; echo $?'
same date-r 'date -u -r words.txt +%Y-%m-%d'
same date-d 'date -u -d @0 "+%Y %H:%M"'
# Exercise archive interoperability with an independent format implementation.
if python3 "$(dirname -- "$0")/archives.py" "$BIN" "$W/bin"; then
  pass=$((pass+1))
else
  fail=$((fail+1)); failed="$failed archives"
fi
# dispatch
expect list-has-cat 'exit=0' "$BIN --list | grep -qx cat"
expect unknown-applet 'exit=127' "$BIN nosuchapplet"
expect multicall 'ok
exit=0' "$BIN echo ok"
expect nosuch-link 'hi
exit=0' "cp $W/bin/cat ./nosuch 2>/dev/null; ./nosuch echo hi"
same tail-plus-c 'tail -c +4 words.txt'
same tr-s-one 'echo "aaabbb" | tr -s ab'
same printf-noconv 'printf "hi\n" a b'
same ls-l-dir 'ls -l sub | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"'
same ls-l-total 'ls -l empty' 
same ls-l-file 'ls -l words.txt | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"'
same ls-l-all 'ls -la | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"'
same id-full 'id'
same id-G 'id -G; id -Gn'
same id-un 'id -un'
same id-gn 'id -gn'
same head-pipe 'yes | head -c 5'
same wc-stdin-all 'wc < words.txt'
same wc-pipe 'cat words.txt | wc'
same wc-two 'wc words.txt big.bin'
same nl-s 'nl -s: -w3 spaces.txt'
same seq-opt-bad 'seq -x 3; echo $?' 
expect grep-E-works 'exit=0' "grep -E a words.txt >/dev/null"


# regex grep
same grep-bre 'grep "a.pha" words.txt'
same grep-bre-star 'grep "^al*" words.txt'
same grep-bre-anchor 'grep "a$" words.txt'
same grep-bre-group 'grep "\(al\|be\)" words.txt'
same grep-bre-interval 'grep "p\{2\}" case.txt'
same grep-E-alt 'grep -E "alpha|gamma" words.txt'
same grep-E-plus 'grep -E "p+le" case.txt'
same grep-E-class 'grep -E "^[[:upper:]]" case.txt'
same grep-E-neg 'grep -E "^[^abc]" words.txt'
same grep-E-count 'grep -Ec "a" words.txt case.txt'
same grep-E-i 'grep -Ei "^apple$" case.txt'
same grep-E-w 'grep -Ew "two|five" spaces.txt'
same grep-E-x 'grep -Ex "al.*" words.txt'
same grep-E-o 'grep -Eo "[a-z]+a" words.txt'
same grep-E-on 'grep -Eon "[0-9]+" nums.txt'
same grep-E-bad 'grep -E "(" words.txt; echo $?'
same grep-E-backref 'echo "abab abcd" | grep -Eo "(ab)\\1"'
same grep-E-m 'grep -Em 2 "a" words.txt'
same grep-E-r 'grep -Er "deep" sub | sort'
same grep-E-v 'grep -Ev "a" words.txt'
same grep-E-empty 'grep -E "" nonl.txt'
same grep-E-brace-literal 'echo "a{b" | grep -E "a{b"'
same grep-w-regex 'grep -w "fiv." spaces.txt; echo $?'
same grep-two-e 'grep -e alpha -e beta words.txt'
# grep context (GNU grep 3.8 prtext/prpending): -A -B -C -NUM, "--" between
# groups and between files, and how context combines with the other options.
GR='printf "a\nb\nx\nc\nd\ne\nx\nf\nx\ng\nh\ni\nj\nx\n" > f; seq 1 20 > n;'
same grep-ctx-C "$GR grep -n -C1 x f; grep -C 2 x f; grep -C0 x f; grep -nC 9 x f"
same grep-ctx-A-B "$GR grep -A1 x f; grep -B2 -n x f; grep -A 1 -B 2 -n 1 n; grep -A0 -n x f; grep -B0 x f; grep -A 100 j f"
same grep-ctx-num "$GR grep -2 -n 5 n; grep -1 -A3 -n 5 n; grep -A1 -C3 -n 5 n; grep -12 x f | head -3; grep -1 -0 -n 5 n; grep -C1 -A0 -n 10 n; grep -12 -3 -n 10 n; grep -n2 5 n; grep -2n 15 n; grep -C1 -2 -n 9 n; grep -2 -C1 -n 9 n; grep -00 -n 5 n"
same grep-ctx-b "$GR grep -b -A1 x f; grep -nb -B1 -A1 g f; grep -bo -C1 x f; printf \"ab\nxx\nab\n\" | grep -o -b -A1 b"
same grep-ctx-files "$GR grep -H -n -C1 x f n; grep -C1 x f n; grep -A1 x f f; grep -C1 -n 1 n f; grep -h -B1 x f f | head -6; grep -c -C2 x f n"
same grep-ctx-v "$GR grep -v -A1 \"[a-h]\" f; grep -vn -m2 -A1 \"[a-e]\" f; grep -vc -A1 x f; grep -v -C1 -n \"[a-j]\" f"
same grep-ctx-m "$GR grep -m2 -A3 x f; grep -n -m2 -A3 x f; grep -m1 -A2 -c x f; grep -m0 -A1 x f; echo \$?; grep -m1 -B5 -n x f; grep -m 3 -C1 -n x f n"
same grep-ctx-o "$GR grep -o -C1 x f; grep -on -B1 x f; grep -ov -C1 x f; echo \$?; grep -onv -C1 x f; grep -on -A1 \"x\\|c\" f; grep -o -A1 -n \"[cx]\" f"
same grep-ctx-quiet "$GR grep -l -C1 x f n; grep -q -C1 x f; echo \$?; grep -c -A5 x f"
same grep-ctx-bad "$GR grep -A x x f; echo \$?; grep -A -1 x f; echo \$?; grep -C 1x x f; echo \$?; grep -B \"\" x f; echo \$?; grep -A \" +1\" x f; echo \$?; grep -A 99999999999999999999 x f | wc -l"
same grep-ctx-edge "printf \"x\nx\n\" | grep -A1 x; printf \"x\na\nb\nx\" | grep -A1 x; printf \"a\nx\nb\nc\nd\nx\n\" | grep -B1 -A1 -n x; printf \"a\nb\n\" | grep -C1 x; echo \$?; printf \"x\n\" | grep -B3 x"
same touch-d-fraction "touch -d '2026-01-02 03:04:05.123456789' f; TZ=UTC stat -c '%y' f; touch -d '2026-01-02 03:04:05,5' g; TZ=UTC stat -c '%y' g"
# patch (GNU patch 2.7.6); tests/patch_fuzz.py compares hunk placement, fuzz, rejects and backups on random inputs
same patch-long-options 'printf "old\\n" > a; printf "new\\n" > b; diff -u --label a --label a a b > changes; patch --strip 0 --inp changes; cat a'
same patch-posix-name 'printf '"'"'old\n'"'"' > longest; cp longest x; printf '"'"'%s\n'"'"' '"'"'--- longest'"'"' '"'"'+++ x'"'"' '"'"'@@ -1 +1 @@'"'"' '"'"'-old'"'"' '"'"'+new'"'"' > change; patch --posix -p0 -i change; cat longest x'
same patch-posix-delete 'printf '"'"'old\n'"'"' > old; printf '"'"'%s\n'"'"' '"'"'--- old'"'"' '"'"'+++ /dev/null'"'"' '"'"'@@ -1 +0,0 @@'"'"' '"'"'-old'"'"' > change; patch --posix -p0 -i change; test -f old && wc -c < old'
same patch-posix-backup 'printf '"'"'first\nkeep\nold\nlast\n'"'"' > target; printf '"'"'%s\n'"'"' '"'"'--- target'"'"' '"'"'+++ target'"'"' '"'"'@@ -1,3 +1,3 @@'"'"' '"'"' keep'"'"' '"'"'-old'"'"' '"'"'+new'"'"' '"'"' last'"'"' > change; POSIXLY_CORRECT=1 patch -p0 -i change; cat target; test ! -e target.orig'
PF='seq 1 10 > a; seq 1 10 | sed "s/^5$/five/" > b; seq 1 6 > c; seq 1 6 | sed "s/^2$/two/" > d; mkdir -p src/x; seq 1 10 > src/x/a; touch -d "2026-01-02 03:04:05" a b c d src/x/a;'
same patch-multi "$PF diff -u a b > m.diff; diff -u c d | sed 's/^+++ d/+++ c/; s/^--- c/--- c/' >> m.diff; sed -i 's/^+++ b/+++ a/' m.diff; patch < m.diff; echo \$?; cat a c"
same patch-strip "$PF diff -u src/x/a b | sed 's#^--- src/x/a#--- old/src/x/a#; s#^+++ b#+++ new/src/x/a#' > p.diff; patch -p1 < p.diff; echo \$?; cat src/x/a; patch -p1 -R < p.diff; echo \$?; patch -p9 < p.diff; echo \$?"
same patch-index "$PF diff -u a b | sed '1,2d' > body; { echo 'Index: a'; echo '--- a'; echo '+++ a'; cat body; } > i.diff; patch < i.diff; echo \$?; cat a"
same patch-create-delete "$PF diff -u /dev/null b | sed 's#^+++ b#+++ newdir/newfile#; s#\t.*##' > cr.diff; patch < cr.diff; echo \$?; cat newdir/newfile; diff -u c /dev/null | sed 's#\t.*##' > del.diff; patch < del.diff; echo \$?; ls c 2>&1; patch < del.diff; echo \$?; patch < cr.diff; echo \$?"
same patch-output-reject "$PF diff -u a b | sed 's/^+++ b/+++ a/; s#\t.*##' > o.diff; patch -o out < o.diff; echo \$?; cat out; cat a | head -5; sed 's/^5$/FIVE/' a > a2; mv a2 a; patch -r my.rej < o.diff; echo \$?; cat my.rej; ls"
same patch-dir-empty "$PF diff -u a b | sed 's/^+++ b/+++ a/; s#\t.*##' > o.diff; mkdir w; cp a w/; patch -d w < o.diff; echo \$?; cat w/a; printf '1\n' > one; printf -- '--- one\n+++ one\n@@ -1 +0,0 @@\n-1\n' > e.diff; patch -E < e.diff; echo \$?; ls one 2>&1"
same patch-nonl "printf 'a\nb' > f; printf 'a\nc' > g; diff -u f g | sed 's/^+++ g/+++ f/; s#\t.*##' > n.diff; patch < n.diff; echo \$?; od -c f; printf 'x\ny\n' > h; printf -- '--- h\n+++ h\n@@ -1,2 +1,2 @@\n x\n-y\n+z\n\\\\ No newline at end of file\n' > n2.diff; patch < n2.diff; echo \$?; od -c h"
same patch-ifdef 'printf "before\nold\nmid\ndrop\nend\n" > target; printf "before\nnew\nextra\nmid\nend\nadd\n" > after; diff -u --label target --label target target after > changes; patch --ifdef=FEATURE < changes; cat target'
same patch-ifdef-context 'printf "before\nold\nend\n" > target; printf "before\nnew\nend\n" > after; diff -c --label target --label target target after > changes; patch -D FEATURE -o result < changes; cat result'
expect patch-ed-script 'patching file target
a
.
inserted
c
exit=0' 'printf "a\nb\nc\n" > target; printf "a\n.\ninserted\nc\n" > after; diff -e target after > edits; patch -e target edits && cat target'
expect patch-ed-dry-run 'checking file target
a
b
exit=0' 'printf "a\nb\n" > target; printf "2d\n" > edits; patch --ed --dry-run target edits && cat target'
same patch-ignore-whitespace 'printf "before one\nold one\nkeep two\n" > a; printf "before one\nnew one\nextra\nkeep two\n" > b; diff -u --label target --label target a b > change; printf "before\t one   \nold   one\nkeep\ttwo\n" > target; patch --ignore-whitespace < change; cat target'
same patch-ignore-whitespace-reverse 'printf "x a\n" > a; printf "x b\n" > b; diff -u --label target --label target a b > change; printf "x\t b" > target; patch -lR < change; od -c target'
same patch-normal-context "$PF diff a b > n.diff; patch a n.diff; echo \$?; cat a; diff -c c d | sed 's/^--- d/--- c/; s#\t.*##' > c.diff; patch < c.diff; echo \$?; cat c"
same patch-garbage "echo hello | patch; echo \$?; printf '' | patch; echo \$?"
# diff (GNU diffutils 3.8); tests/diff_fuzz.py compares the edit scripts on random inputs
DF='printf "a\nb\nc\n" > x; printf "a\nB\nc\nd" > y; touch -d "2026-01-02 03:04:05.123456789" x y; mkdir -p d1/sub d2/sub d1/only1 d1/o2; echo 1 > d1/f; echo 2 > d2/f; echo s > d1/sub/s; echo t > d2/sub/s; echo o > d1/o; mkdir d2/o; : > d2/o2; echo same > d1/eq; echo same > d2/eq;'
same diff-formats "$DF TZ=UTC diff x y; echo \$?; TZ=UTC diff -c x y; TZ=America/Los_Angeles diff -u x y; diff -U0 x y; diff -C1 x y | tail -n +3; diff -e x y; echo \$?"
same diff-same-qs "$DF diff x x; echo \$?; diff -s x x; echo \$?; diff -q x y; echo \$?; diff -qs x x"
same diff-binary "printf 'a\0b\n' > b1; printf 'a\0c\n' > b2; diff b1 b2; echo \$?; diff -a b1 b2 | od -c | head -3"
same diff-dirs "$DF diff d1 d2; echo \$?; diff -r d1 d2; echo \$?; diff -ru d1 d2 | grep -v '^[-+][-+][-+] '; diff -qr d1 d2; echo \$?"
same diff-dir-file "$DF cp x d1/x; diff x d1; echo \$?; diff d1 y; echo \$?"
same diff-N-dash "$DF diff -N x nonexist; echo \$?; diff -N nonexist x; echo \$?; diff -u -N x nonexist | tail -n +3; diff x nonexist 2>/dev/null; echo \$?"
same diff-stdin "printf 'a\nb\nc\n' > x; printf 'a\n' | diff - x; echo \$?; printf 'a\nb\nc\n' | diff x -; echo \$?"
same diff-ignore "printf 'a  b\nC\n\nx\n' > p; printf 'a b \nc\nx\n' > q; diff -b p q; echo \$?; diff -w p q; echo \$?; diff -i p q; echo \$?; diff -ibB p q; echo \$?; printf 'b\n' > r; printf 'b' > s; diff -b r s; echo \$?; diff -w -u r s | tail -n +3"
same diff-ed-newline "printf 'a\nb' > p; printf 'a\nc\n' > q; diff -e p q 2>&1; echo \$?; printf 'a\nb\n' > r; diff -e p r 2>&1; echo \$?; printf 'x\n.\ny\n' > t; diff -e q t"
same diff-empty-formats "printf 'a\nb\n' > p; : > e; diff -u e p | tail -n +3; diff -c p e | tail -n +3; diff e p; diff -e p e"
same diff-usage "diff 2>/dev/null; echo \$?; diff x 2>/dev/null; echo \$?; diff -U x a b 2>/dev/null; echo \$?"
# grep -z -Z -L -f -s, and -o -w (GNU grep 3.8)
GZ='printf "alpha\nbeta\n" > ga; printf "gamma\n" > gb; : > gempty; printf "x\n\ny\n" > gblank; printf "alpha\ngamma\n" > gpats;'
same grep-L "$GZ grep -L alpha ga gb; echo \$?; grep -L zzz ga; echo \$?; grep -L alpha ga; echo \$?; grep -Lv alpha ga gb; echo \$?"
same grep-l-L-last "$GZ grep -l -L alpha ga gb; echo \$?; grep -L -l alpha ga gb; echo \$?; grep -L -c alpha ga gb"
same grep-Z "$GZ grep -lZ a ga gb | od -c; grep -LZ alpha ga gb | od -c; grep -HZn alpha ga | od -c; grep -cZ a ga gb | od -c"
same grep-z "printf 'one\ntwo\0three\0' | grep -z 'one.two' | od -c; printf 'one\ntwo\0three\0' | grep -z '^two'; echo \$?; printf 'one\ntwo\0three\0' | grep -z 'one\$'; echo \$?; printf 'a\0b\0a' | grep -zc a; printf 'a\0b\0a' | grep -zn a | od -c"
same grep-z-ctx "printf 'a\0b\0c\0d\0a\0' | grep -z -A1 a | od -c; printf 'xa\0b\0' | grep -zo a | od -c; printf 'a\0b\0' | grep -zb b | od -c"
same grep-f "$GZ grep -f gpats ga gb; echo \$?; grep -f gempty ga; echo \$?; grep -vf gempty ga; echo \$?; grep -c -f gblank ga; grep -e beta -f gpats ga gb; echo beta | grep -f - ga"
same grep-f-missing "$GZ grep -f gnope ga 2>/dev/null; echo \$?"
same grep-f-cluster "$GZ grep -nf gpats ga gb; grep -cfgpats ga"
same grep-s "$GZ grep -s alpha gnope ga; echo \$?; grep -s alpha gnope; echo \$?; grep -q alpha gnope ga 2>/dev/null; echo \$?; grep -sq alpha gnope ga; echo \$?; grep alpha gnope 2>&1 >/dev/null | wc -l"
same grep-o-w "printf 'cat, catalog cat.\ncat cat\nbobcat cat\n' | grep -ow cat; printf 'cat cat\n' | grep -bow cat; printf 'a-b a\n' | grep -ow 'a'; printf 'x \\\\(y\\\\) z\n' | grep -o -w -E '(y)|z'"
same grep-F-o "printf \"a.c abc a.c\n[x]*\n\" | grep -Fo a.c; printf \"[x]*\n\" | grep -F -o \"[x]*\"; printf \"A.C\n\" | grep -Fio a.c; printf \"a\\\\\\\\b\n\" | grep -Fc \"a\\\\\\\\b\""
same grep-b "grep -b a words.txt; grep -bn -e alpha -e delta words.txt; grep -bo l words.txt; grep -bc a words.txt"
# regex leftmost-longest (GNU grep/sed/expr semantics; src/nebox/regex.nelua)
same re-alt-prefix-o 'echo abcd | grep -oE "ab|abc"'
same re-alt-prefix-ladder 'echo abcd | grep -oE "a|ab|abc|abcd"; echo "xyz xy x" | grep -oE "x|xy|xyz"'
same re-alt-prefix-mid 'echo abcabc | grep -oE "abc|a|ab"; echo foobar | grep -oE "foo|foobar"'
same re-alt-prefix-i 'echo ABCD | grep -ioE "ab|abc"'
same re-alt-prefix-bre 'echo abcd | grep -o "ab\|abc"'
same re-alt-groups 'echo abcd | sed -E "s/(a|ab)(c|bcd)(d*)/[\1][\2][\3]/"'
same re-alt-groups-anchored 'echo abcd | sed -E "s/(a|ab)(c|bcd)(d*)$/[\1][\2][\3]/"'
same re-alt-groups-two 'echo aaa | sed -E "s/(a|aa)(a|aa)/[\1][\2]/"; echo xyz | sed -E "s/(x|xy)(z|yz)/[\1][\2]/"'
same re-alt-groups-opt 'echo abab | sed -E "s/(ab|a)(bab)?/[\1][\2]/"; echo xyxyxyz | sed -E "s/(xy)*(xyz)?/[\1][\2]/"'
same re-alt-either 'echo ab | sed -E "s/(a)|(b)/[\1][\2]/g"; echo aXbXc | sed -E "s/(X|Xb)/[\1]/g"'
same re-star-group-empty 'echo b | sed -E "s/(a*)*/[\1]/"; echo b | sed -E "s/(a*)+/[\1]/"'
same re-star-group-full 'echo aaa | sed -E "s/(a*)*/[\1]/"; echo aaa | sed -E "s/(a*)+/[\1]/"; expr aaa : "\(a*\)*"'
same re-star-group-last 'echo aaa | sed -E "s/(a|aa)*/[\1]/"; echo abba | sed -E "s/(a|b|ab|ba)*/[\1]/"; echo aa | sed -E "s/(a?)*/[\1]/"'
same re-star-group-nested 'echo abc | sed -E "s/(a(b)?)+/[\1][\2]/"; echo aba | sed -E "s/(a(b)?)+/[\1][\2]/"'
same re-star-group-greedy 'echo zzz | sed -E "s/(z)*(z*)/[\1][\2]/"; echo ab | sed -E "s/(a*)(ab)*(b*)/[\1][\2][\3]/"; echo aab | sed -E "s/(a*)(ab)*(b*)/[\1][\2][\3]/"'
same re-star-group-interval 'echo aaa | sed -E "s/(a{1,2})*/[\1]/"; echo aba | sed -E "s/(a|b){2}/[\1]/"'
same re-star-unused-group 'echo ac | sed "s/a\(b\)*c/[\1]/"; echo abc | sed "s/\(b\)*c/[\1]/"'
same re-empty-branch 'echo xaax | sed -E "s/(a|)+/[\1]/g"; echo abab | sed -E "s/(|a)*/[\1]/"; echo abab | grep -oE "(|ab)*"'
same re-empty-branch-top 'echo abc | sed -E "s/a||b/X/g"; echo abc | grep -E "a||b"; echo abc | grep -oE "(a|)"'
same re-empty-match-o 'echo abc | grep -oE "x*"; echo $?; echo abc | grep -E "x*"; echo $?; echo abc | grep -oE "()"; echo $?'
same re-wordb-longest 'echo "abc abd" | sed -E "s/\<(ab|abc)\>/[\1]/g"; echo "the cat" | sed -E "s/\b(c|ca)t?/[\1]/g"'
same re-backref-longest 'echo abcabc | sed "s/\(.*\)\1/[\1]/"; echo abcabcx | sed "s/\(.*\)\1/[\1]/"; echo aaaa | sed -E "s/(a*)\1/[\1]/"'
same re-backref-expr 'expr xabcabcx : "x\(.*\)\1"; expr aaa : "\(a*\)\1"'
same re-backref-alt 'echo abab | sed -E "s/(a|ab)(ab|b)\1/[\1][\2]/"; echo abcabcabc | sed -E "s/(abc)*\1/[\1]/"; echo xx | sed -E "s/(x)\1*/[\1]/"'
same re-backref-o 'echo "aa aaa" | grep -oE "(a*)\1"; echo aaaaaaaa | grep -oE "(a|aa)*\1a"; echo Abab | grep -ioE "(ab)\1"'
same re-backref-unset 'echo ac | grep -E "a(b)?\1c"; echo $?; echo ac | grep -E "a(b)*\1c"; echo $?; echo abbc | sed -E "s/a(b)*\1c/[\1]/"'
same re-expr-longest 'expr abcd : "ab\|abc"; expr abcd : "\(ab\|abc\)"; expr xyz : "x\(y\|yz\)"; expr xyz : "\(x\|xy\)\(z\|yz\)"'
same re-sed-g-empty 'echo abc | sed "s/x*/-/g"; echo abc | sed -E "s/b*/-/g"; echo baaac | sed -E "s/a*/-/g"; echo hello | sed "s/l*/X/g"'
same re-sed-g-empty-groups 'echo abc | sed -E "s/(a|ab)*/[&]/g"; echo aXbXc | sed "s/b*/-/g"'
same re-sed-n-empty 'echo baaac | sed -E "s/a*/-/2"; echo baaac | sed -E "s/a*/-/3"; echo baaac | sed -E "s/a*/-/3g"; echo abc | sed -E "s/x*/-/2"'
same re-pathological 'A=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; echo $A | grep -cE "(a|aa)*b"; echo $?; echo ${A}b | grep -oE "(a|aa)*b"; echo $A$A$A | grep -cE "(a|aa)*b"; echo $A | sed -E "s/(a|aa)*b/X/"'
same re-pathological-backref 'A=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; echo $A | grep -cE "(a|aa)*\1b"; echo $?; echo $A | grep -cE "(a|aa)*\1a"'
# GNU grep does not finish this one within the harness timeout; nebox stops at
# its thread bound and reports "pattern too complex" (exit 2).
expect re-too-complex 'exit=2' 'head -c 400 /dev/zero | tr "\\0" a | grep -cE "(.*)(.*)(.*)\3\2\1" 2>/dev/null'
expect re-too-complex-sed 'exit=4' 'head -c 400 /dev/zero | tr "\\0" a | sed -E "s/(.*)(.*)(.*)\3\2\1/X/" 2>/dev/null'
# grep parses brackets with its glibc regcomp and dfa.c ports, which take
# single-character equivalence classes and collating symbols (C locale).
same grep-equiv 'echo a | grep "[[=a=]]"; echo $?; echo b- | grep -o "[[.b.][.-.]]*"; echo a | grep "[[=ab=]]"; echo $?'
# GNU expr backtracks for hours here; nebox stops at its thread bound
# with status 3 (EXPR_FAILURE, as for glibc's matcher failing).
expect re-too-complex-expr 'exit=3' 'expr "$(head -c 400 /dev/zero | tr "\\0" a)" : "\(.*\)\(.*\)\(.*\)\3\2\1" 2>/dev/null'
# cmp / comm / tac
same cmp-same 'cmp words.txt words.txt; echo $?'
same cmp-diff 'cmp words.txt case.txt; echo $?'
same cmp-eof 'cmp words.txt link; printf "x" >> link2; cat words.txt >> link2; cmp words.txt link2; echo $?'
same cmp-s 'cmp -s words.txt nums.txt; echo $?'
same cmp-l 'cmp -l words.txt case.txt | head -3; echo $?'
same comm-basic 'sort words.txt > a; sort case.txt > b; comm a b'
same comm-12 'sort words.txt > a; sort words.txt > b; comm -12 a b'
same comm-3 'sort words.txt > a; sort case.txt > b; comm -3 a b'
same tac-basic 'tac words.txt'
same tac-nonl 'tac nonl.txt words.txt'
# fold / paste / expand / unexpand
same fold-w 'fold -w 5 words.txt'
same fold-s 'fold -s -w 8 spaces.txt'
same fold-tab 'printf "a\tb\tc\td\n" | fold -w 10'
same paste-two 'paste words.txt nums.txt'
same paste-d 'paste -d, words.txt nums.txt case.txt'
same paste-s 'paste -s words.txt'
same paste-sd 'paste -s -d "+-" nums.txt'
same expand-default 'expand spaces.txt'
same expand-t4 'expand -t 4 spaces.txt'
same expand-list 'printf "\ta\tb\tc\n" | expand -t 3,6,12'
same unexpand-leading 'printf "        a  b\n    c\n" | unexpand'
same unexpand-a 'printf "a        b        c\n" | unexpand -a'
same unexpand-t4 'printf "    x\n        y\n" | unexpand -t 4'
# checksums
same cksum-file 'cksum words.txt nums.txt'
same cksum-stdin 'cksum < big.bin'
same md5-file 'md5sum words.txt big.bin'
same md5-stdin 'md5sum < nonl.txt'
same sha1-file 'sha1sum words.txt big.bin'
same sha256-file 'sha256sum words.txt big.bin nonl.txt'
same sha256-empty 'sha256sum zero'
same md5-check 'md5sum words.txt nums.txt > sums; md5sum -c sums; echo $?'
same sha256-check-bad 'sha256sum words.txt > sums; echo x >> words.txt; sha256sum -c sums 2>/dev/null; echo $?'
# base64 / strings / split
same base64-enc 'base64 words.txt'
same base64-wrap 'base64 -w 0 big.bin; echo'
same base64-big 'base64 big.bin'
same base64-dec 'base64 words.txt | base64 -d'
same base64-roundtrip 'base64 big.bin | base64 -d | cksum'
same base64-w10 'base64 -w 10 words.txt'
same strings-min 'strings -n 3 big.bin | head -5; echo'
same strings-text 'strings words.txt'
same split-l 'split -l 2 words.txt part.; cat part.aa part.ab part.ac'
same split-b 'split -b 70000 big.bin; ls'
same split-d 'split -d -l 1 nums.txt n; ls'
same split-a 'split -a 3 -l 3 words.txt; ls'
# du / stat
same du-s 'du -s sub'
same du-a 'du -a sub | sort'
same du-b 'du -b words.txt nums.txt'
same du-sh 'du -sh sub'
same du-c 'du -c words.txt nums.txt'
same du-k 'du -k . | sort'
same stat-c 'stat -c "%n %s %F %a" words.txt sub zero'
same stat-link 'stat -c "%N %F" link'
same stat-L 'stat -L -c "%n %s %F" link'
same stat-u 'stat -c "%u %g %U %G %h" words.txt'
same stat-missing 'stat -c %n nosuch; echo $?'
# chown / chgrp
same chown-self 'chown $(id -u) words.txt; echo $?'
same chown-name 'chown $(id -un):$(id -gn) words.txt; echo $?'
same chgrp-self 'chgrp $(id -g) words.txt; echo $?'
same chown-R 'chown -R $(id -u) sub; echo $?'
same chown-bad-user 'chown nosuchuser words.txt 2>/dev/null; echo $?'
# mktemp / truncate / realpath / link / unlink
same mktemp-u 'f=$(mktemp -u -p . foo.XXXXXX); case "$f" in ./foo.??????) echo ok;; *) echo "$f";; esac'
same mktemp-file 'f=$(mktemp -p .); test -f "$f" && echo yes; rm "$f"'
same mktemp-dir 'd=$(mktemp -d -p . dir.XXXX); test -d "$d" && echo yes; rmdir "$d"'
same mktemp-fewx 'mktemp -p . ab.XX 2>/dev/null; echo $?'
same truncate-s 'truncate -s 10 words.txt; wc -c words.txt'
same truncate-grow 'truncate -s 100 nonl.txt; wc -c nonl.txt'
same truncate-plus 'truncate -s +5 nonl.txt; truncate -s -3 words.txt; wc -c nonl.txt words.txt'
same truncate-new 'truncate -s 1k newfile; wc -c newfile'
same truncate-c 'truncate -c -s 5 nosuch; echo $?; ls'
same truncate-r 'truncate -r words.txt nums.txt; wc -c nums.txt'
same realpath-basic 'realpath sub/deep/../deep/file | sed "s|^$PWD||"'
same realpath-link 'realpath link | sed "s|^$PWD||"'
same realpath-s 'realpath -s link | sed "s|^$PWD||"'
same realpath-m 'realpath -m nosuch/dir | sed "s|^$PWD||"'
same realpath-missing 'realpath nosuch/dir 2>/dev/null; echo $?'
same realpath-e 'realpath -e nosuch 2>/dev/null; echo $?'
same link-basic 'link words.txt hard; stat -c %h hard'
same unlink-basic 'unlink words.txt; ls'
same unlink-missing 'unlink nosuch 2>/dev/null; echo $?'
# whoami / groups / tty
same whoami 'whoami'
same groups 'groups'
same tty-notty 'tty < /dev/null; echo $?'
same tty-s 'tty -s < words.txt; echo $?'
# xargs / timeout
same xargs-echo 'cat words.txt | xargs'
same xargs-n 'cat words.txt | xargs -n 2'
same xargs-n1 'cat words.txt | xargs -n 1 echo got'
same xargs-I 'cat words.txt | xargs -I {} echo "<{}>"'
same xargs-0 'printf "a b\0c\0" | xargs -0 -n 1'
same xargs-quotes 'printf "\"a b\" c\n" | xargs -n 1'
same xargs-r 'printf "" | xargs -r echo nothing; echo $?'
same xargs-empty 'printf "" | xargs echo nothing'
same xargs-fail 'echo x | xargs false; echo $?'
same xargs-nocmd 'echo x | xargs nosuchcmd 2>/dev/null; echo $?'
same xargs-t 'echo a b | xargs -t echo 2>&1'
same timeout-ok 'timeout 5 echo fine; echo $?'
same timeout-expire 'timeout 0.2 sleep 5; echo $?'
same timeout-s 'timeout -s KILL 0.2 sleep 5; echo $?'
same timeout-status 'timeout 5 sh -c "exit 3"; echo $?'
same timeout-nocmd 'timeout 1 nosuchcmd 2>/dev/null; echo $?'
# expr / factor
same expr-arith 'expr 1 + 2 \* 3'
same expr-paren 'expr \( 1 + 2 \) \* 3'
same expr-div 'expr -7 / 2; expr -7 % 2; expr 7 / -2'
same expr-cmp 'expr 3 \< 5; expr abc = abc; expr abc \> abd; echo $?'
same expr-str 'expr length hello; expr substr hello 2 3; expr index hello l'
same expr-match 'expr abcdef : "ab\(c.\)"; expr abcdef : "abc"; expr abcdef : "x"; echo $?'
same expr-match-kw 'expr match foobar "fo*"'
same expr-or 'expr 0 \| 5; expr "" \| 0; echo $?; expr 2 \& 3; expr 2 \& 0; echo $?'
same expr-zero 'expr 0; echo $?'
same expr-divzero 'expr 1 / 0 2>/dev/null; echo $?'
same expr-syntax 'expr 1 + 2>/dev/null; echo $?'
same expr-plus-kw 'expr + match'
same factor-basic 'factor 1 2 12 97 360 1001'
same factor-stdin 'echo "100 65537" | factor'
expect factor-read-error 'factor: error reading input: Is a directory
exit=1' 'factor < / 2>&1'
same factor-big 'factor 600851475143'
same factor-u64-max 'factor 18446744073709551615'
same factor-u64-semiprime 'factor 18446743979220271189'
same factor-wide 'factor 18446744073709551629 18447025548687638549 170141183460469231731687303715884105727'
expect factor-prime-square '5316911983139663487003542222693990401: 2305843009213693951 2305843009213693951
exit=0' 'factor 5316911983139663487003542222693990401'
expect factor-near-square '5316911983139663417828251946283171871: 2305843009213693921 2305843009213693951
99999999999999999999999999999999999999: 3 3 11 909090909090909091 1111111111111111111
exit=0' 'factor 5316911983139663417828251946283171871 99999999999999999999999999999999999999'
same factor-bad 'factor abc 2>/dev/null; echo $?'
# sed
same sed-literal-reuse 'printf "a.b aXb a.b\n" | sed -n -e "/a\\.b/s//[&]/2p"'
same sed-literal-binary 'printf "aa\000x\naa\000aa\n" | sed -z "s/aa/X/g"'
same sed-literal-utf8 'printf "éaéaß\n" | LC_ALL=C.UTF-8 sed "s/a/Q/g;s/é/E/2"'
same sed-s 'sed "s/a/X/" words.txt'
same sed-s-g 'sed "s/a/X/g" words.txt'
same sed-s-n 'sed -n "s/alpha/ALPHA/p" words.txt'
same sed-s-amp 'sed "s/al.*/[&]/" words.txt'
same sed-s-group 'sed "s/\(.\)\(.*\)/\2\1/" words.txt'
same sed-E 'sed -E "s/(a|e)+/_/g" words.txt'
same sed-s-nth 'echo aaaa | sed "s/a/b/3"'
same sed-s-nthg 'echo aaaa | sed "s/a/b/2g"'
same sed-s-I 'sed "s/APPLE/x/I" case.txt'
same sed-s-delim 'sed "s|a|/|g" words.txt'
same sed-s-case 'sed "s/\(.*\)/\U\1/" words.txt; sed -E "s/(.)(.*)/\u\1\L\2/" case.txt'
same sed-s-newline 'sed "s/a/a\n/" words.txt'
same sed-s-empty-match 'echo abc | sed "s/x*/-/g"'
same sed-d 'sed "/a/d" words.txt'
same sed-d-range 'sed "2,4d" words.txt'
same sed-d-last 'sed "\$d" words.txt'
same sed-p 'sed -n "2p;4p" words.txt'
same sed-p-range-re 'sed -n "/beta/,/delta/p" words.txt'
same sed-p-step 'seq 10 | sed -n "1~3p"'
same sed-p-plus 'seq 10 | sed -n "/4/,+2p"'
same sed-p-mult 'seq 10 | sed -n "2,~4p"'
same sed-zero-addr 'seq 5 | sed -n "0,/1/p"; seq 5 | sed -n "1,/1/p"'
same sed-negate 'sed -n "/a/!p" words.txt'
same sed-a 'sed "2a appended" words.txt'
same sed-a-classic 'sed "2a\\
appended" words.txt'
same sed-i-cmd 'sed "1i inserted" words.txt'
same sed-c 'sed "2,3c changed" words.txt'
same sed-c-single 'sed "/gamma/c gone" words.txt'
same sed-eq 'sed -n "/a/=" words.txt'
same sed-q 'sed 3q words.txt; echo $?'
same sed-q-exit 'sed "2q5" words.txt; echo $?'
same sed-Q 'sed 3Q words.txt'
same sed-y 'sed "y/abc/ABC/" words.txt'
same sed-N 'sed "N;s/\n/+/" words.txt'
same sed-N-last 'seq 3 | sed N'
same sed-hold 'sed -n "1!G;h;\$p" words.txt'
same sed-x 'sed -n "x;\$p" words.txt'
same sed-P-D 'printf "a\nb\nc\n" | sed -n "N;P;D"'
same sed-n-cmd 'seq 6 | sed -n "n;p"'
same sed-branch 'seq 5 | sed ":a;N;\$!ba;s/\n/,/g"'
same sed-t 'echo aaa | sed ":x;s/a/b/;tx"'
same sed-T 'printf "a\nb\n" | sed "s/a/X/;Tskip;s/\$/!/;:skip"'
same sed-block 'sed -n "/a/{s/a/A/;p}" words.txt'
same sed-block-nested 'seq 10 | sed -n "/1/{/0/{p};}"'
same sed-multi-e 'sed -e "s/a/1/" -e "s/e/2/" words.txt'
same sed-script-file 'printf "s/a/1/\n2d\n" > s.sed; sed -f s.sed words.txt'
same sed-semicolon-ws 'sed "s/a/1/ ; s/e/2/" words.txt'
same sed-comment 'sed "# comment
s/a/1/" words.txt'
same sed-hash-n 'sed "#n
2p" words.txt'
same sed-nonl 'sed "s/no/NO/" nonl.txt'
same sed-multi-file 'sed -n "\$p" words.txt nums.txt'
same sed-separate 'sed -s -n "\$p" words.txt nums.txt'
same sed-inplace 'sed -i "s/a/X/g" words.txt; cat words.txt'
same sed-inplace-suffix 'sed -i.bak "1d" words.txt; cat words.txt words.txt.bak'
same sed-w 'sed -n "/a/w out.txt" words.txt; cat out.txt'
same sed-r-cmd 'sed "1r nums.txt" words.txt'
same sed-l 'printf "a\tb\001\n" | sed -n l'
same sed-z 'sed "2z" words.txt'
same sed-regex-last 'sed -n "/beta/{s//BETA/;p}" words.txt'
same sed-bad 'sed "s/a/" words.txt 2>/dev/null; echo $?'
same sed-unknown 'sed "k" words.txt 2>/dev/null; echo $?'
same sed-stdin 'cat words.txt | sed 1d'
same sed-empty-pattern-space 'printf "\n\n" | sed "s/^$/E/"'
same sed-anchors-g 'echo aaa | sed "s/^a/b/g"; echo aaa | sed "s/a\$/b/g"'
# sed M flag (REG_NEWLINE, GNU sed 4.9), \` \' buffer anchors, -z, e
same sed-M-anchors 'printf "a\nb\nc\n" | sed "N;N;s/^/>/Mg"; printf "a\nb\nc\n" | sed "N;N;s/\$/</Mg"; printf "a\nb\nc\n" | sed "N;N;s/^/>/g"; printf "x\n\ny\n" | sed "N;N;s/^\$/E/Mg"; echo aaa | sed "s/^a/b/Mg"; printf "ab\ncd\n" | sed "N;s/^c/X/M;s/b\$/Y/M"; printf "ab\ncd\n" | sed -E "N;s/^c|b\$/X/Mg"'
same sed-M-newline 'printf "ab\ncd\n" | sed "N;s/b.c/X/M"; printf "ab\ncd\n" | sed "N;s/b.c/X/"; printf "ab\ncd\n" | sed "N;s/b[^x]c/X/M"; printf "ab\ncd\n" | sed "N;s/b[^x]c/X/"; printf "ab\ncd\n" | sed "N;s/b\\nc/X/M"; printf "ab\ncd\n" | sed -E "N;s/b[^[:alpha:]]c/X/m"'
same sed-M-address 'printf "ab\ncd\nef\n" | sed -n "N;N;/^cd\$/Mp"; printf "ab\ncd\n" | sed -n "N;/^cd\$/p"; printf "ab\ncd\n" | sed -n "N;/B\$/IMp;/B\$/MIp;/B\$/Ip"; printf "ab\ncd\n" | sed -n "N;/^cd\$/mp" 2>/dev/null; echo $?'
same sed-buffer-anchors 'printf "ab\ncd\n" | sed "N;s/\`/</Mg"; printf "ab\ncd\n" | sed "N;s/\`a\|^c/X/Mg"; printf "ab\ncd\n" | sed "N;s/b\x27\|d\x27/X/Mg"; printf "ab\ncd\n" | sed "N;s/\`a/X/;s/d\x27/Y/"; echo ab | grep "b\x27"; echo ab | grep -c "\`a"; echo ab | sed -E "s/\`a|b\x27/_/g"'
same sed-z 'printf "one\0two\0three" | sed -z "s/^t/T/" | od -c; printf "a\0b\0" | sed -z "N;P;D" | od -c; printf "a\0b\0" | sed -z "N;s/\n/+/;l" | od -c; printf "a\0b\0" | sed -z "G;H;\$!d;x" | od -c; printf "a\nb\n" | sed -z "s/\n/,/g"'
same sed-z-text 'printf "a\0b\0" | sed -z "1i\\
hello
\$a end
=" | od -c; printf "a\0b\0" | sed -z "1c\\
hi" | od -c; printf "a\0b\0" | sed -z "1,2c hi" | od -c; printf "x\0" | sed -z -n "p;w /dev/stdout" | od -c; printf "a\0b\0" | sed -z -s "F;\$!d" | od -c; printf "a\0b\0" | sed --null-data -n "\$p" | od -c'
same sed-z-l 'printf "abcdefghij\0" | sed -z -n "l 5" | od -c; printf "a\nb\0" | sed -z -n l | od -c; printf "a\0b" | sed -z "N;l;P;D" | od -c; printf "a\0b" | sed -z p | od -c'
same sed-missing-newline 'printf a | sed p; printf "a\nb" | sed "p;="; printf a | sed "a x"; printf a > m1; printf b > m2; sed -s p m1 m2; sed p m1 m2; printf a | sed "l;F"; printf a | sed -n "p;p"; printf a | sed "w /dev/stdout"; printf "a\nb" | sed -n "w out
s/b/B/w out2
W out3"; od -c out; od -c out2; od -c out3; printf "x\ny" | sed "s/x/X/w /dev/stdout"'
same sed-z-M 'printf "a\nb\0c\nd\0" | sed -z "s/^/>/Mg;s/\$/</Mg" | od -c; printf "a\nb\0" | sed -z "s/a.b/X/M" | od -c; printf "a\nb\0" | sed -z "s/a[^x]b/X/M" | od -c; printf "a\nb\0" | sed -z "s/a.b/X/" | od -c'
same sed-z-files 'printf "a\0b" > z1; printf "c\0" > z2; sed -z p z1 z2 | od -c; sed -z -s "\$p" z1 z2 | od -c; sed -zi "s/a/A/" z1; od -c z1'
same sed-e-cmd 'printf "echo hi\nb\n" | sed 1e; printf "a\nb\n" | sed "1e echo X"; printf "a\n" | sed -n "e printf \"x\\\\ny\"
p"; printf "a\nb\n" | sed "2e echo X;echo Y"; printf "x\n" | sed "1e echo -n Q"; printf "a\n" | sed "e exit 3"; echo $?; printf "a\nb\n" | sed -n "\$!{e echo X
};p"; printf "a\n" | sed "1e echo 1
1e echo 2
1i\\
ins
1a app"'
same sed-e-ps 'printf "printf \"1\\\\n\\\\n\"\n" | sed e | od -c; printf "true\n" | sed e; printf "echo a\0" | sed -z e | od -c; printf "a\nb\n" | sed "s/.*/echo [&]/e"; printf "a\n" | sed "s/a/false/e;p"; printf "x\n" | sed "s/x/echo a; echo b/e"; printf "x\n" | sed "s/x/echo hi/ep;s/hi/HI/w /dev/stdout"; printf "a\n" | sed -n "s/a/echo z/gpe"; printf "a\n" | sed -n "s/a/echo z/gep"; printf "a\n" | sed "s/a/echo z/pp" 2>/dev/null; echo $?; printf "a\nb\n" | sed "s/b/echo B/e;s/a/echo A/e"'
# find
same find-all 'find . | sort'
same find-name 'find . -name "*.txt" | sort'
same find-iname 'find . -iname "WORDS*" | sort'
same find-type-f 'find . -type f | sort'
same find-type-d 'find . -type d | sort'
same find-type-l 'find . -type l'
same find-maxdepth 'find . -maxdepth 1 | sort'
same find-mindepth 'find . -mindepth 2 | sort'
same find-empty 'find . -empty | sort'
same find-size 'find . -type f -size +50k | sort; find . -type f -size -1k | sort; find . -size 0 | sort'
same find-size-c 'find . -type f -size +100c -size -200000c | sort'
same find-path 'find . -path "*deep*" | sort'
same find-not 'find . -type f ! -name "*.txt" | sort; find . -type f -not -name "*.txt" | sort'
same find-or 'find . -name "nums.txt" -o -name "case.txt" | sort'
same find-paren 'find . \( -name "*.txt" -o -name "*.bin" \) -size +100c | sort'
same find-prune 'find . -name sub -prune -o -type f -print | sort'
same find-print0 'find . -name "*.txt" -print0 | tr "\0" "\n" | sort'
same find-exec 'find . -name "nu*.txt" -exec cat {} \;'
same find-exec-plus 'find . -name "*.txt" -exec echo got {} + | tr " " "\n" | sort'
same find-delete 'find . -name "*.txt" -delete; find . | sort'
same find-delete-dir 'find sub -delete; ls'
same find-newer 'touch -d @0 old; find . -newer big.bin -o -name old -prune | sort | head -1 >/dev/null; find . -newer old -type f | sort'
same find-perm 'find . -perm 640; find . -type f -perm -644 | sort; find . -perm /100 -type f'
same find-depth 'find sub -depth | sort'
same find-start 'find sub empty | sort'
same find-nomatch 'find . -name nosuch; echo $?'
same find-missing 'find nosuch 2>/dev/null; echo $?'
same find-bad 'find . -foo 2>/dev/null; echo $?'
same find-regex 'find . -regex ".*/[a-c].*txt" | sort'
same find-links 'ln words.txt w2; find . -type f -links 2 | sort'
same find-user 'find . -type f -user $(id -un) | sort'
same find-mtime 'find . -type f -mtime -1 | sort; find . -mtime +100'
same find-quit 'find . -name "*.txt" -quit; echo $?'
same find-true-false 'find . -maxdepth 0 -true; find . -false; echo $?'
# install / df
same install-file 'install words.txt dest; stat -c "%a %s" dest'
same install-m 'install -m 600 words.txt dest; stat -c %a dest'
same install-dir 'install -d -m 700 newdir/sub; stat -c "%a %F" newdir/sub'
same install-D 'install -D words.txt a/b/c; stat -c "%a" a/b/c'
same install-t 'install -t sub words.txt nums.txt; ls sub'
same install-many 'install words.txt nums.txt empty; ls empty'
same install-p 'install -p words.txt dest; test dest -nt words.txt || test words.txt -nt dest || echo same'
same df-header 'df . | head -1; echo $?'
same df-mount 'df . | wc -l; df -P / | tail -1 | wc -w'
same df-h 'df -h . | head -1'
same df-missing 'df nosuch 2>/dev/null; echo $?'
# od / hexdump
same od-default 'od words.txt'
same od-c 'od -c words.txt'
same od-x 'od -x words.txt'
same od-tx1 'od -An -tx1 words.txt'
same od-tx1-v 'od -v -tx1 big.bin | head -3'
same od-b 'od -b nonl.txt'
same od-td4 'printf "\377\377\377\377\001\000\000\000" | od -td4'
same od-tu2 'od -tu2 nums.txt'
same od-ta 'od -ta words.txt'
same od-Ax 'od -Ax -tx1 words.txt'
same od-An-c 'od -An -c nonl.txt'
same od-j 'od -j 10 -N 8 -c words.txt'
same od-dup 'head -c 64 /dev/zero | od; head -c 64 /dev/zero | od -v'
same od-stdin 'od < nums.txt'
same od-tx8 'od -tx8 words.txt'
same od-to1 'od -to1 case.txt'
same od-multi 'od -tx1 -c nonl.txt'
expect hexdump-C '00000000  61 6c 70 68 61 0a 62 65  74 61 0a 67 61 6d 6d 61  |alpha.beta.gamma|
00000010  0a 64 65 6c 74 61 0a 61  6c 70 68 61 0a           |.delta.alpha.|
0000001d
exit=0' "hexdump -C words.txt"
expect hexdump-default '0000000 3031 390a 310a 3030 2d0a 0a33 2e32 0a35
0000010
exit=0' "hexdump nums.txt"
expect hexdump-n '3
exit=0' "hexdump -C -n 20 big.bin | wc -l"
expect hexdump-s '00000010  0a 64 65 6c 74 61 0a 61  6c 70 68 61 0a           |.delta.alpha.|
0000001d
exit=0' "hexdump -C -s 16 words.txt"
expect hexdump-dup '00000000  00 00 00 00 00 00 00 00  00 00 00 00 00 00 00 00  |................|
*
00000040
exit=0' "head -c 64 /dev/zero | hexdump -C"
same hexdump-b 'hexdump -b nonl.txt'
same hexdump-x 'hexdump -x words.txt'
# shuf / tsort / free
same shuf-sorted 'shuf words.txt | sort'
same shuf-n 'shuf -n 2 words.txt | wc -l'
same shuf-i 'shuf -i 1-5 | sort -n'
same shuf-e 'shuf -e a b c | sort'
same shuf-r 'shuf -r -n 5 -e x | uniq'
same shuf-o 'shuf -o out words.txt; sort out; rm out'
same tsort-basic 'printf "a b\nb c\na c\n" | tsort'
same tsort-order 'printf "c a\nb a\nd b\n" | tsort'
same tsort-single 'printf "x x\n" | tsort'
same tsort-loop 'printf "a b\nb a\n" | tsort 2>/dev/null; echo $?'
same tsort-odd 'printf "a b c\n" | tsort 2>/dev/null; echo $?'
same free-header 'free | head -1; free -h | wc -l; free -m | tail -1 | wc -w'
# sort keys, tr classes, tail -f, ls flags
same sort-k2 'printf "b 2\na 3\nc 1\n" | sort -k2'
same sort-k2n 'printf "b 10\na 9\nc 100\n" | sort -k2n; printf "b 10\na 9\nc 100\n" | sort -k2 -n'
same sort-t 'sort -t: -k2 fields.txt; sort -t: -k3,3r fields.txt'
same sort-k-range 'printf "x b 1\ny a 2\nz a 1\n" | sort -k2,2 -k3,3n'
same sort-k-char 'printf "abc\nabd\naba\n" | sort -k1.3'
same sort-b 'printf "  b\n a\nc\n" | sort -b; printf "  b\n a\nc\n" | sort'
same sort-s 'printf "a 2\na 1\nb 0\n" | sort -s -k1,1'
same sort-c 'sort -c words.txt 2>/dev/null; echo $?; seq 5 | sort -c; echo $?'
same sort-C 'sort -C nums.txt; echo $?'
same sort-u-key 'printf "a 1\na 2\nb 1\n" | sort -u -k1,1'
same sort-k-bad 'sort -k 0 words.txt 2>/dev/null; echo $?'
same tr-class 'echo "Hello World 123" | tr "[:upper:]" "[:lower:]"'
same tr-class-d 'echo "Hello World 123" | tr -d "[:digit:][:space:]"'
same tr-class-s 'echo "a   b    c" | tr -s "[:blank:]"'
same tr-repeat 'echo hello | tr "a-z" "[x*]"'
same tr-repeat-n 'echo hello | tr "el" "[a*2]"'
same tr-class-c 'echo "ab1!" | tr -c "[:alnum:]" _'
same touch-d 'touch -d @86400 t1; touch -d "2020-01-02 03:04:05" t2; touch -d 2001-02-03 t3; stat -c "%Y %n" t1 t2 t3'
same touch-r 'touch -r zero words.txt; test words.txt -nt zero || test zero -nt words.txt || echo same'
same touch-t 'touch -t 202001020304.05 t 2>/dev/null; echo $?'
same tail-f 'timeout 1 tail -f words.txt; echo $?'
same tail-f-grow '(sleep 0.3; echo more >> words.txt) & timeout 2 tail -f words.txt; echo $?'
same ls-r 'ls -r'
same ls-S 'ls -S'
same ls-t 'touch -d @1000 words.txt; touch -d @2000 nums.txt; ls -t | head -3; ls -tr | tail -3'
same ls-lh 'ls -lh big.bin words.txt | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"'
same ls-i 'ls -i words.txt | wc -w; ls -i words.txt | cut -d" " -f2'
same ls-n 'ls -n words.txt | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"'
same ls-A 'ls -A'
same ls-lS 'ls -lS | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"'
# ls output formats and column layout (GNU ls 9.1 calculate_columns). Block
# counts and inode numbers come from /usr/share/zoneinfo, which is identical
# for both runs; the fixture copies differ in both.
LSC='unset COLUMNS TABSIZE; mkdir c; cd c; touch a bb ccc dddd eeeee ffffff ggggggg hhhhhhhhh iiiiiiiiiiii j k lmnopqrstuv;'
Z=/usr/share/zoneinfo
same ls-C-default "$LSC ls -C; ls -x; ls -m"
same ls-C-widths "$LSC for w in 1 2 3 4 5 9 10 11 12 13 20 30 31 40 79 80 200; do echo w=\$w; ls -C -w \$w; ls -x -w \$w; ls -m -w\$w; done"
same ls-C-w0 "$LSC ls -C -w 0; ls -x -w0; ls -m -w 0; ls -C -w 99999999999999999999999; ls -C -w 0x10; ls -C -w 010"
same ls-C-columns-env "$LSC COLUMNS=30 ls -C; COLUMNS=0 ls -x; COLUMNS=' +25' ls -m; COLUMNS= ls -C; COLUMNS=abc ls -C 2>&1; COLUMNS='30 ' ls -x 2>&1; COLUMNS=abc ls -1 2>&1 | head -2; COLUMNS=abc ls -C -w 40 2>&1"
same ls-C-tabs "$LSC ls -C -T 0 -w 40; ls -C -T 3 -w 40; ls -x -T 4 -w 50; TABSIZE=4 ls -C -w 40; TABSIZE=0x2 ls -x -w 40; TABSIZE=abc ls -C 2>&1; TABSIZE= ls -C -T 0 2>&1; TABSIZE=abc ls -m 2>&1 | head -1"
same ls-C-bad "ls -w x; echo \$?; ls -w; echo \$?; ls -w -1; echo \$?; ls -T x; echo \$?; ls -w ''; echo \$?; ls -j; echo \$?; ls --nope; echo \$?"
same ls-C-last-wins "$LSC ls -l -C -w 30; ls -C -l | head -1; ls -C -1 | head -2; ls -1 -C -w 30; ls -m -1 | head -1; ls -m -l | head -1; ls -l -m -w 30; ls -l -1 a | cut -c1-10; ls -x -C -w 30; ls -C -x -w 30"
same ls-C-empty 'ls -C empty; ls -x empty; ls -m empty; ls -sm empty; ls -sC empty; echo end'
same ls-C-zoneinfo "unset COLUMNS; ls -C $Z/America; ls -x -w 120 $Z/Europe; ls -m $Z/Asia; ls -C -w 50 $Z/Australia $Z/Pacific"
same ls-C-classify 'mkfifo p; chmod +x nums.txt; ls -CF; ls -xp -w 40; ls -mF; ls -F; ls -CF -w 30 sub link nums.txt p; rm p'
same ls-C-operands 'unset COLUMNS; ls -C words.txt nums.txt sub empty case.txt; ls -x -w 30 sub empty words.txt fields.txt spaces.txt; ls -m nope words.txt sub; ls -Cd sub empty words.txt'
same ls-C-R 'unset COLUMNS; ls -RC -w 40; ls -R; ls -Rm sub'
same ls-s "ls -s $Z/Europe | head -8; ls -sC -w 70 $Z/Europe; ls -sx $Z/Asia | head -5; ls -sm $Z/Australia; ls -sh $Z/America | head -5; ls -shC $Z/Australia; ls -sk $Z/Australia | head -3; ls -sd $Z/UTC $Z/Australia"
same ls-s-empty "mkdir e; touch e/a e/bb e/ccc; ls -s e; ls -sC e; ls -sm e; ls -s1 e"
same ls-i-columns "ls -i $Z/Australia | head -4; ls -iC -w 100 $Z/Australia; ls -ix -w 90 $Z/Australia; ls -im $Z/Australia; ls -is $Z/Australia | head -3; ls -isC -w 80 $Z/Australia"
same ls-l-s-i "ls -lsi $Z/Australia | head -5 | sed 's/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//'; ls -ls $Z/Europe/London $Z/Europe | sed 's/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//' | head -4"
same ls-l-operand-widths 'mkdir -p d; for i in 1 2 3 4 5 6 7 8 9 10 11; do mkdir d/s$i; done; ls -l words.txt d | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"; ls -ld words.txt d | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"'
same ls-g-o-G 'ls -g words.txt | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"; ls -o words.txt | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"; ls -lG words.txt | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"; ls -go sub | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"; ls -gn words.txt | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"'
same ls-l-dev 'ls -l /dev/null /dev/zero /dev/full | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"; ls -l /dev/null words.txt | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"'
same ls-lF 'mkfifo p; chmod +x nums.txt; ln -s sub dl; ln -s nope dangling; ln -s ../words.txt sub/up; ls -lF | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"; ls -lp | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"; ls -lF sub | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"; rm p'
same ls-symlink-operand 'ln -s sub dl; ls dl; ls -p dl; ls -F dl; ls -d dl; ls -l dl | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"; ls -C dl link'
same ls-sort-X-v 'touch a.c b.a c.b d noext.z .h.a x.1.10 x.1.9 x.1.2 v10 v9 v1.1; ls -X; ls -Xr; ls -v; ls -vr; ls -aX; ls -lvX | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"'
same ls-u-c 'touch -a -d @1000 words.txt; touch -a -d @2000 nums.txt; touch -a -d @3000 case.txt; ls -u | tail -3; ls -ur | head -3; ls -lu words.txt | cut -d" " -f6-; ls -lu | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//" | head -3; ls -ltu | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//" | tail -3; ls -l -u -t -r | head -3 | sed "s/[A-Z][a-z][a-z] *[0-9]* [0-9:]*//"; chmod 600 fields.txt; ls -c | head -1; ls -tc | head -1; ls -ct -r | tail -1'
same ls-I-B 'touch a~ .b~ c.txt~; ls -B; ls -aB; ls -I "*.txt"; ls -a -I "*"; ls -A -I "[a-f]*" -I "*.bin"; ls -I "*~" -B -1; ls -d -I words.txt words.txt'
same ls-q 'unset COLUMNS; touch "$(printf "a\tb")" "$(printf "c\200d")" eeeeeeeeeeee ffffffffff gg hhh; ls -C -w 30; ls -m -w 16; ls -q; ls -qC -w 30; ls -qN'
same ls-r-operands 'ls -r sub empty words.txt nums.txt; ls -S big.bin words.txt sub; ls -t words.txt nums.txt > /dev/null; echo $?'
same ls-permute 'ls sub -d; ls words.txt -i -- -x 2>/dev/null | wc -l'
# dd / diff
same dd-copy 'dd if=words.txt of=out status=none; cmp words.txt out; echo $?'
same dd-bs-count 'dd if=big.bin of=out bs=1000 count=3 status=none; wc -c out'
same dd-skip-seek 'dd if=big.bin of=out bs=100 skip=5 count=2 status=none; cksum out; dd if=words.txt of=out2 bs=10 seek=2 status=none; wc -c out2'
same dd-stdin 'cat words.txt | dd bs=7 status=none | cmp - words.txt; echo $?'
same dd-notrunc 'cp words.txt out; dd if=nums.txt of=out conv=notrunc status=none; cat out'
same dd-sync 'dd if=words.txt of=out bs=16 conv=sync status=none; wc -c out'
same dd-big 'dd if=big.bin of=out bs=64k status=none; cmp big.bin out; echo $?'
same dd-bad 'dd foo=bar 2>/dev/null; echo $?'

same diff-long-label 'printf "old\n" > a; printf "new\n" > b; diff a --unif=0 --label OLD --label=NEW b; echo $?'
same diff-ignore-matching 'printf "# first\nkey=old\n" > a; printf "# second\nkey=new\n" > b; diff --ignore-matching-lines="^#" a b; printf "# first\n\n" > a; printf "# second\n" > b; diff -BI "^#" a b; echo $?'
same diff-ignore-repeat 'printf "x1\ny2\n" > a; printf "y3\nx4\n" > b; diff -I "^x" -I "^y" a b; echo $?; diff -I "^x" -I "^z" a b; echo $?'
same diff-ignore-case-regex 'printf "a\n" > a; printf "A\nB\n" > b; diff -iI "^b" a b; echo $?'
same diff-function-unified 'printf "void sample()\na\nb\nold\n" > a; sed s/old/new/ a > b; diff --show-c-function -U0 -L A -L B a b'
same diff-function-context 'printf "//// Setup\na\nb\nold\n" > a; sed s/old/new/ a > b; diff --context=1 --show-function-line="^/" --label=A --label=B a b'

same diff-rcs 'printf "one\nold\nx\nremove\nz\n" > a; printf "one\nnew\nx\nz\nappend" > b; diff --rcs a b'
same diff-rcs-missing-newline 'printf hello > a; printf "hello\n" > b; diff -n a b'
same diff-excludes 'mkdir -p a/inner/generated b/inner/generated; touch a/inner/skip.o b/inner/skip2.o a/inner/generated/new; echo a > a/inner/main; echo b > b/inner/main; printf "*.o  \ngenerated\n" > excludes; diff -r --exclude-from=excludes a b; echo $?; diff -rX - -x main a b < excludes; echo $?'
same diff-line-templates 'printf "same\nleft\nend" > a; printf "same\nright\nend" > b; diff --old-line-format="[-%02dn]%l%%" --new-line-format="[+%xn]%L" --unchanged-line-format="%L" a b'
same diff-group-templates 'printf "a\nb\nc\nd\n" > a; printf "a\nx\ny\nc\nd\ne\n" > b; diff --changed-group-format="[old:%df-%dl/new:%dF-%dL]%(n=N?even:%(n=1?one:many))%<%>" --unchanged-group-format="[%dn/%dN]%=" --new-group-format="add:%>" a b'
same diff-template-character-literal 'printf "a\n" > a; printf "b\n" > b; diff --old-line-format="%c'"'"'X'"'"'%l%c'"'"'\012'"'"'" --new-line-format="%c'"'"'\011'"'"'%L" a b'
same diff-template-empty 'printf "a\n" > a; printf "b\n" > b; diff --line-format= a b; echo $?; diff --changed-group-format="%% %q" a b; echo $?'
same diff-ifdef 'printf "same\nold\nkeep\nremove\nend\n" > a; printf "same\nnew\nkeep\nend\nadd\n" > b; diff --ifdef=CHOICE a b'
same diff-ifdef-ignored 'printf "same\nOLD" > a; printf "same\nNEW" > b; diff -D SYMBOL -I "^\(OLD\|NEW\)$" a b; diff -D SYMBOL -s a a'
same diff-ifdef-nonl 'printf left > a; printf right > b; diff -D CHOICE a b'
same diff-side-by-side 'printf "a\nboth\nremoving\nlast" > a; printf "changed\nboth\nlast\nadded\n" > b; diff -y a b'
same diff-side-width 'printf "some\ttabs\nsame\nlongtext\n" > a; printf "other\ttabs\nsame\nlongtext\n" > b; diff --side-by-side --width=24 --tabsize=4 --expand-tabs a b'
same diff-side-common 'printf "one\ncommon line\n" > a; printf "two\ncommon line\n" > b; diff -yW20 --left-column a b; diff -yW20 --suppress-common-lines a b; diff -yW20 a a'
same diff-long-dir 'mkdir a b; printf "old\n" > a/item; printf "new\n" > b/item; diff a --recursive --brief b; echo $?'
same diff-same 'diff words.txt words.txt; echo $?'
same diff-normal 'diff words.txt case.txt; echo $?'
same diff-add 'seq 5 > a; seq 7 > b; diff a b; echo $?'
same diff-del 'seq 7 > a; seq 5 > b; diff a b'
same diff-mid 'printf "a\nb\nc\nd\n" > a; printf "a\nx\ny\nd\n" > b; diff a b'
same diff-u 'printf "a\nb\nc\nd\ne\nf\ng\nh\ni\nj\n" > a; printf "a\nb\nc\nX\ne\nf\ng\nh\ni\nj\n" > b; diff -u a b | tail -n +3'
same diff-u-two 'seq 20 > a; seq 20 | sed "3d;18s/18/X/" > b; diff -u a b | tail -n +3'
same diff-u-header 'diff -u words.txt case.txt | head -2 | cut -f1'
same diff-U0 'seq 9 > a; seq 9 | sed "5d" > b; diff -U0 a b | tail -n +3'
same diff-q 'diff -q words.txt case.txt; echo $?; diff -q words.txt words.txt; echo $?'
same diff-s 'diff -s words.txt words.txt'
same diff-i 'printf "Hello\n" > a; printf "hello\n" > b; diff -i a b; echo $?; diff a b; echo $?'
same diff-w 'printf "a b\n" > a; printf "ab\n" > b; diff -w a b; echo $?; diff -b a b; echo $?'
same diff-b 'printf "a   b\n" > a; printf "a b\n" > b; diff -b a b; echo $?'
same diff-nonl 'printf "a\nb" > a; printf "a\nb\n" > b; diff a b; echo $?'
same diff-nonl-u 'printf "a\nb" > a; printf "a\nc" > b; diff -u a b | tail -n +3'
same diff-empty 'printf "" > a; diff a words.txt; echo $?'
same diff-missing 'diff nosuch words.txt 2>/dev/null; echo $?'
same diff-N 'diff -N nosuch words.txt | head -1; echo $?'
same diff-dir 'cp words.txt sub/; diff words.txt sub; echo $?'
same diff-long 'seq 1000 > a; seq 1000 | sed "500s/.*/X/;700d;900a Y" > b; diff a b'
same diff-all-diff 'seq 3 > a; seq 4 6 > b; diff a b'
# date -d: gnulib parse-datetime's grammar, against GNU date 9.1 (fixed bases only)
same date-d-abs "export TZ=America/New_York; for d in 2026-01-31 '2026-07-04 12:34:56' 2026-07-04T12:34:56 2026-07-04T12:34:56Z '2026-07-04 12:34:56.5 +0200' '2026-07-04 12:34 -05:30' '2026-07-04 12:34 UTC' 07/04/2026 7/4/26 '2026-07-04 3:04 pm' '2026-07-04 12:00 am' @0 @1767323045.25 @-1.5; do date -d \"\$d\" '+%F %T.%N %z'; done"
same date-d-rel "export TZ=America/New_York; for d in '2026-01-31 +1 month' '2026-01-31 1 month ago' '2024-02-29 +1 year' '2026-07-04 +2 weeks' '2026-07-04 next day' '2026-07-04 last month' '2026-07-04 +1 fortnight' '2026-07-04 3 days ago' '2026-07-04 yesterday' '2026-07-04 tomorrow 10:00' '2026-11-07 13:00 14 days ago' '2026-03-08 12:00 1 day'; do date -d \"\$d\" '+%F %T %z'; done"
same date-d-zone-quirk "export TZ=America/New_York; date -d '2026-03-08 01:30 +1 hour' '+%F %T %z'; date -d '2026-03-08 12:00 -1 day' '+%F %T %z'; date -d '2026-07-04 10:00 +90 minutes' 2>/dev/null; echo \$?"
same date-d-invalid "for d in bogus 2026-13-01 2026-02-30 25:00 noon '2026-07-04 13:00 pm'; do date -d \"\$d\" 2>/dev/null; echo \$?; done"
# local time: date, stat, ls -l, diff -u and touch against GNU with explicit TZ
# values (zone files, POSIX TZ strings, odd names) and fixed instants
same date-tz-zones 'for z in UTC Japan EST5EDT EST5 "<+0530>-5:30" :Asia/Kolkata Asia/Kolkata "" XYZ JST-9 Europe/Dublin Australia/Lord_Howe America/St_Johns Etc/GMT+5 "NZST-12NZDT,M9.5.0,M4.1.0/3" America "<+05>-5" "EST+5EDT,M3.2.0/2,M11.1.0/2" XYZ-3:30 Factory GMT0 :UTC; do for t in 0 1700000000; do TZ=$z date -d @$t "+[$z] %F %T %z %:z %::z %:::z %Z %s"; done; done'
same date-tz-unset '(unset TZ; date -d @1700000000 "+%F %T %z %Z")'
same date-tz-dst-ny 'for t in 1710053999 1710054000 1730611799 1730611800 1730615399 1730615400 -5000000000 99999999999; do TZ=America/New_York date -d @$t "+%F %T %z %Z %s"; done'
same date-tz-dst-half 'for t in 1712413800 1712415600 1712417400 1696087800 1696089600 1696091400; do TZ=Australia/Lord_Howe date -d @$t "+%F %T %z %:::z %Z"; done'
same date-tz-lmt 'for t in -2000000000 -3000000000; do TZ=Asia/Kolkata date -d @$t "+%F %T %z %::z %:::z %Z"; done'
same date-tz-default 'TZ=America/New_York date -d @0; TZ=America/New_York date -R -d @0; TZ=Asia/Kolkata date -R -d @0; TZ=America/New_York date -u -d @0; TZ=Asia/Tokyo date -u -d @0 "+%Z %z"'
same date-tz-years 'for t in -62167219200 -62198755200 -100000000000 253402300800 -67768040609740800 99999999999999999 67767976233316800; do TZ=America/New_York date -d @$t "+%Y|%C|%y|%G|%g|%F|%s|%c|%x|%D"; echo $?; done'
same date-fmt-flags 'for c in a A b B c C d D e F g G h H I j k l m M n N p P q r R s S t T u U V w W x X y Y z Z % + Q : 1; do for p in "" E O ^ "#" - _ 0 + 6 _6 -6 06 ^6 "#6" +6 +2 3 _1 12 _12 +12 -12 ^# 0_ _0; do printf "%s=[%s] " "$p$c" "$(TZ=America/New_York date -d @1710053999 "+%$p$c")"; done; echo; done'
same date-fmt-tz 'TZ=Asia/Kolkata date -d @0 "+%::::z|%:5z|%4z|%8:z|%10::z|%_z|%-z|%0:z|%:|%::x|%E:z|%-:::z|%_10:::z|end%"; TZ=America/New_York date -d @0 "+%6%d|%%|%-%|x%5"'
same date-fmt-week 'for t in 0 86400 1104537600 1135987200 1167523200 1199145600 1230681600 1262217600 1293753600 1609372800 1609459200 1640995200 -86400 -31536000; do TZ=UTC date -d @$t "+%G-W%V-%u %g %U %W %j %a"; done'
same date-fmt-ns '/usr/bin/touch -d @1710053999.123456780 n1; /usr/bin/touch -d @1710053999.0000012 n2; for f in n1 n2; do TZ=America/New_York date -r $f "+%N|%-N|%_N|%3N|%-3N|%_3N|%12N|%-12N|%_12N|%+12N|%1N|%9N|%T.%6N %Z"; done'
same date-bad 'date -d @0 +%F extra; echo $?; date -R -d @0 +%F; echo $?'
same stat-tz '/usr/bin/touch -d @1710053999.5 f; /usr/bin/touch -a -d @1730611800 f; for z in America/New_York Asia/Kolkata UTC; do TZ=$z stat -c "%y|%x" f; TZ=$z stat f | grep -E "^(Access|Modify): [0-9]"; done'
same ls-l-tz '/usr/bin/touch -d @1000000000 old; for z in America/New_York Asia/Kolkata; do TZ=$z ls -l old | cut -d" " -f6-; done; touch new; ls -l new | cut -d" " -f6- | sed "s/[0-9][0-9]:[0-9][0-9]/HH:MM/"'
same diff-u-tz '/usr/bin/touch -d @1710053999.25 a; seq 2 > b; /usr/bin/touch -d @1730611800 b; for z in America/New_York Asia/Kolkata; do TZ=$z diff -u a b | head -2; done'
same touch-tz 'export TZ=America/New_York; touch -d "2024-07-01 12:00:00" a; touch -d "2024-11-03 01:30:00" b; touch -d 2024-01-15 c; touch -t 202411030130 d; touch -t 201612312359.60 e; stat -c "%Y %n" a b c d e; touch -d "2024-03-10 02:30:00" f; echo $?; touch -t 202403100230 f; echo $?; touch -d "2020-02-30" f; echo $?; touch -d "2016-12-31 23:59:60" f; echo $?; ls'
same touch-tz-half 'TZ=Australia/Lord_Howe touch -d "2024-04-07 01:45:00" a; TZ=Australia/Lord_Howe touch -d "2023-10-01 02:15:00" b; echo $?; stat -c "%Y %n" a'
same date-tz-tzdir 'TZDIR=/usr/share/zoneinfo/America TZ=New_York date -d @0 "+%T %Z"; TZDIR=/usr/share/zoneinfo/Asia TZ=:Kolkata date -d @0 "+%T %Z"; TZDIR= TZ=Japan date -d @0 "+%T %Z"'
# an unknown zone keeps its leading letters at UTC, and a TZDIR without the
# zone makes the name a POSIX string (Asia, +0000), as in glibc
same date-tz-unknown-name 'TZ=Foo/Bar date -d @0 "+%z %Z"; TZ=:Foo date -d @0 "+%z %Z"'
same date-tz-tzdir-missing 'TZDIR=/nonexistent TZ=Asia/Tokyo date -d @0 "+%T %Z"'
# seq: floating operands, precision, -w, -f, separators, big integers
same seq-float 'seq 0 0.1 1; seq 1 0.5 3; seq 5 -1.5 0; seq .5 3; seq 1.5; seq 0.1 0.2 0.5; seq 1 0.3 2.2; seq 0 0.01 0.03; seq 1 0.000001 1.000003; seq 1.1 1.1 7.7; seq 100 -0.1 99.5; seq -1 0.1 0; seq 0.000001 0.0000005 0.000003'
seq_cases='seq 1 0.1 1.3; seq 0 0.2 1; seq 0.3 0.3 1.8; seq 2 -1 -2; seq 10 -3 -3; seq -1 -0.5 0; seq 3 1; seq 1 1; seq 0; seq 1.000000000000000000001 2'
same seq-float-2 "$seq_cases"
same seq-exp 'seq 1e2 | tail -2; seq 1e-2 1e-2 5e-2; seq 1.0e1 12; seq 1.25e1 1 14; seq 1 1e2 300; seq 1e3 1e3 3e3; seq 1E2 1E2 3E2; seq 1e-1 2e-1 9e-1'
same seq-w-float 'seq -w 1 0.5 3; seq -w -1 1; seq -w 0.1 0.1 1; seq -w .5 3; seq -w +1 03; seq -w 1. 3; seq -w 001 3; seq -w 1e1 1e2 120; seq -w 1.5e1 17; seq -w 1E-1 0.1 0.3; seq -w 1 -0.5 -1; seq -w -5 -2.5 5; seq -w -0.5 0.25 1; seq -w 1e-3 1 3; seq -w -.5 .5; seq -w 9 11; seq -w 8 1 12; seq -w -- -3 1; seq -w 0x1 3'
same seq-f 'seq -f "%.3e" 1 3; seq -f "x%%%gy" 1 2; seq -f "%5.1f|" 1 2; seq -f "%-8g|" 1 2; seq -f "%+08.2f" -1 1; seq -f "%#g" 1 2; seq -f "%'"'"'g" 1000 1001; seq -f %Lg 1 2; seq -f %E 1 2; seq -f %G 1e-10 1e-10 2e-10; seq -f %F 1 2; seq -f %g 999998 1000001; seq --format=%.2f 1 2; seq -f%03.0f 8 10'
same seq-f-bad 'for f in % %d a %g%g "%%" "%5" "%-" "%.f%" "%Q"; do seq -f "$f" 1; echo $?; done; seq -w -f %g 1 2; echo $?'
same seq-sep 'seq -s "" 1 3; seq -s ", " 1 3; seq -s "\n" 1 3; seq -ws, 1 3; seq -s: 0018 20; seq --sep=: 1 3; seq --separator ": " 1 3; seq -s "" -f "%04.1f" 1 0.5 2; seq -s, 0.5 2'
same seq-opts 'seq --equal-width 8 10; seq --e 8 10; seq -- -3 -1; seq +1 3; seq " 1" 2; seq 0x10 0x12; seq 0x1p1 1 4; seq 1 0x1.8 5; seq 1 1 0x10 | tail -1'
same seq-bad 'for a in "1 0 2" "1 -0 2" nan "1 nan" "1e5000" "1 2 3 4" "" "4 -s, 6" "-inf 1" "--bogus 1" "--format 1" "-f" "-s" "--s 1" "1x" "x"; do seq $a; echo $?; done; seq ""; echo $?; seq "1 " 2; echo $?'
same seq-big 'seq 18446744073709551614 18446744073709551617; seq 99999999999999999999999 1 100000000000000000000001; seq 2e19 20000000000000000002; seq 18446744073709551615 2 18446744073709551620; seq 18446744073709551615 201 18446744073709552020; seq 2e19 1 20000000000000000003.0; seq 000 2'
same seq-inf 'seq 1 inf | head -3; seq 1 inf inf | head -2; seq inf | head -2; seq 5 1 inf | head -2'
same seq-tiny 'seq 1e-5000 1 | cksum'
same seq-negzero 'seq -0 1'
same seq-f-hexfloat 'seq -f %a 1 1; seq -f %A 2 2; seq -f "%%%#018.3La%%" -0.75 0.125 0.75; seq -f "[%-+#18.2A]" 0x1.ffcp+5 0x1p+4 0x1.ffcp+6; seq -f "%a" 1 inf inf | head -2; seq -f "prefix %a suffix" 0 0.1 0.3'
# awk
. "$(dirname -- "$0")/awk.sh"
# sh
. "$(dirname -- "$0")/sh.sh"
# dispatch
expect mount-rejects-unknown-option 'exit=2' 'mount -t tmpfs -x /mnt'
expect mount-list 'exit=0' 'mount -t proc | grep -q " on /proc type proc "'
expect mount-fstab-filter 'exit=0' '
  set -e
  printf "%s\\n" "bogus /missing bogus defaults,_netdev 0 0" > table
  mount -a -T table -O no_netdev
  mount -a -T table --test-opts rw
  mount -a -T table -O _netdev -t tmpfs
'
if unshare -rm true >/dev/null 2>&1; then
  expect mount-options-private 'exit=0' 'unshare -rm sh -c '"'"'
    set -e
    mkdir volume mirror
    mount -o size=1m,mode=0751,nosuid,nodev,noexec tmpfs volume
    [ "$(stat -c %a volume)" = 751 ]
    mount -t tmpfs | grep -q " on $PWD/volume type tmpfs (rw,nosuid,nodev,noexec,"
    mount --bind -r volume mirror
    mount -t tmpfs | grep -q " on $PWD/mirror type tmpfs (ro,nosuid,nodev,noexec,"
    umount -l mirror
    umount volume
    [ "$(stat -c %a volume)" != 751 ]
  '"'"''
  expect mount-fstab-private 'exit=0' 'unshare -rm sh -c '"'"'
    set -e
    mkdir "with space" later bulk skipped
    escaped="$PWD/with\\040space"
    printf "%s\\n" "tmpfs $escaped auto mode=0701,size=1m 0 0" "tmpfs $PWD/bulk tmpfs mode=0702 0 0" "tmpfs $PWD/skipped tmpfs noauto,mode=0703 0 0" > table
    mount -T table "with space"
    [ "$(stat -c %a "with space")" = 701 ]
    mount -a -T table
    [ "$(stat -c %a bulk)" = 702 ]
    [ "$(stat -c %a skipped)" != 703 ]
    mount -a -T table
    umount "with space" bulk
  '"'"''
fi
expect crond-rejects-unknown 'exit=1' 'crond -x'
expect syslogd-rejects-relative-socket 'exit=1' 'syslogd -np relative'
expect getty-requires-terminal 'exit=1' 'getty'
expect run-parts-selection 'jobs/early
jobs/later
early
later
exit=0' '
  mkdir jobs
  printf "#!/bin/sh\\necho early\\n" > jobs/early
  printf "#!/bin/sh\\necho later\\n" > jobs/later
  cp jobs/later jobs/skip.bak
  touch jobs/nonexecuting
  chmod +x jobs/early jobs/later jobs/skip.bak
  run-parts -t jobs
  run-parts jobs
'
expect mountpoint-root '/ is a mountpoint
exit=0' 'mountpoint /'
expect mountpoint-directory 'sub is not a mountpoint
exit=1' 'mkdir sub; mountpoint sub'
expect mountpoint-quiet 'exit=1' 'mkdir sub; mountpoint -q sub'
expect mountpoint-device-number 'matches
exit=0' 'test "$(mountpoint -d /)" = "$(stat -c %Hd:%Ld /)" && echo matches'
expect mountpoint-device-reject 'exit=1' 'mountpoint -qx /dev/null'
if [ -L "$W/bin/init" ]; then
  expect list-count-theseus '147
exit=0' "$BIN --list | wc -l"
  expect init-requires-pid1 'exit=2' 'init'
else
  expect list-count '146
exit=0' "$BIN --list | wc -l"
fi

echo "nebox tests: $pass passed, $fail failed"
[ -n "$failed" ] && echo "failed:$failed"
[ "$fail" -eq 0 ]
