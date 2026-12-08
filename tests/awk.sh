# awk conformance cases, sourced by tests/run.sh. The reference is
# `gawk --posix` through a wrapper named awk on the reference PATH.
mkdir -p "$W/refbin"
printf '#!/bin/sh\nexec gawk --posix "$@"\n' > "$W/refbin/awk"
chmod +x "$W/refbin/awk"
REFPATH="$W/refbin:"

printf 'alice eng 100\nbob ops 80\ncarol eng 120\ndave ops 90\nerin qa 70\n' > "$W/fixture/emp.txt"
printf 'id,name,qty\n1,apple,3\n2,pear,\n3,fig,10\n' > "$W/fixture/sales.csv"
printf 'para one\nline two\n\n\npara two\n\nlast para\nend\n' > "$W/fixture/paras.txt"
printf 'k1 v1\nk2 v2\nk3 v3\n' > "$W/fixture/left.txt"
printf 'k2 w2\nk3 w3\nk4 w4\nk1 w1\n' > "$W/fixture/right.txt"

# programs, options, operands
same awk-print0 "awk '{ print }' words.txt"
same awk-pattern-only "awk '/a/' words.txt"
same awk-begin-only "awk 'BEGIN { print \"hi\" }' words.txt"
same awk-end-nr "awk 'END { print NR, \$0, NF }' emp.txt"
same awk-stdin-dash "awk '{ print FILENAME \":\" \$1 }' - < emp.txt"
same awk-stdin-implicit "awk 'END { print NR }' < emp.txt"
same awk-F-colon "awk -F: '{ print \$2, NF }' fields.txt"
same awk-F-attached "awk -F, 'NR > 1 { s += \$3 } END { print s }' sales.csv"
same awk-F-tab "printf 'a\\tb c\\n' | awk -F'\\t' '{ print \$2 }'; printf 'atb c\\n' | awk -Ft '{ print \$2 }'"
same awk-F-regex "printf 'a1b22c\\n' | awk -F'[0-9]+' '{ print \$2, NF }'"
same awk-F-pipe-literal "printf 'a|b|c\\n' | awk -F'|' '{ print \$2 }'; printf 'a.b.c\\n' | awk -F. '{ print \$3 }'"
same awk-F-backslash "printf 'a\\\\\\\\b\\n' | awk -F'\\\\\\\\' '{ print \$2 }'"
same awk-v "awk -v x=5 -v 'y=a\\tb' 'BEGIN { print x + 1, y }'"
same awk-v-attached "awk -vn=4 'BEGIN { print n }'"
same awk-operand-assign "awk '{ print v, \$1 }' v=1 left.txt v=2 right.txt"
same awk-operand-assign-stdin "awk 'END { print v, NR }' v=7 < /dev/null"
same awk-operand-assign-order "awk 'BEGIN { print \"b\" v } { print v } END { print \"e\" v }' v=1 words.txt"
same awk-f-files "printf 'BEGIN { x = 1 }\\n' > p1.awk; printf 'END { print x, NR }\\n' > p2.awk; awk -f p1.awk -f p2.awk words.txt"
same awk-f-dashdash "printf '{ print NR \": \" \$0 }\\n' > p.awk; awk -f p.awk -- words.txt"
same awk-dashdash-program "awk -- 'BEGIN { print \"dd\" }'"
same awk-argv "awk 'BEGIN { print ARGC; for (i = 1; i < ARGC; i++) print i, ARGV[i] }' x 'y=1' z"
same awk-argv-modify "awk 'BEGIN { ARGV[1] = \"right.txt\"; ARGC = 2 } { print FILENAME, \$0 }' left.txt nosuch"
same awk-argv-skip-empty "awk 'BEGIN { ARGV[1] = \"\" } { print FILENAME, \$1 }' nosuch left.txt"
same awk-argv-add "awk 'BEGIN { ARGV[ARGC++] = \"left.txt\" } { print FILENAME, \$1 }' right.txt"
same awk-environ "FOO=bar awk 'BEGIN { print ENVIRON[\"FOO\"], length(ENVIRON[\"NOPE_UNSET\"]) }'"
same awk-no-program "awk 2>/dev/null || echo usage-error"
same awk-missing-file "awk '{ print }' nosuch 2>/dev/null || echo failed"
same awk-missing-progfile "awk -f nosuch.awk 2>/dev/null || echo failed"
same awk-syntax-error "awk 'BEGIN { print ( }' 2>/dev/null || echo failed"
same awk-unterminated-string "awk 'BEGIN { print \"abc }' 2>/dev/null || echo failed"
same awk-undefined-function "awk 'BEGIN { f() }' 2>/dev/null || echo failed"
same awk-empty-program "awk '' words.txt; echo rc=\$?"
# records and fields
same awk-fields "printf 'one two  three\\n\\nfour\\tfive\\n' | awk '{ print NF \":\" \$1 \"|\" \$NF \"|\" \$3 }'"
same awk-nf-assign-shrink "printf 'a b c d\\n' | awk '{ NF = 2; print; print NF }'"
same awk-nf-assign-grow "printf 'a b\\n' | awk '{ NF = 4; print; \$6 = \"f\"; print; print NF }'"
same awk-field-assign-rebuild "printf 'a b c\\n' | awk 'BEGIN { OFS = \"-\" } { \$2 = \"X\"; print; print \$0; print \$1, \$3 }'"
same awk-field-assign-beyond "awk 'BEGIN { \$3 = \"c\"; print; print NF; \$0 = \"a b c d\"; \$7 = \"\"; print NF; print }'"
same awk-field-empty-assign "printf 'a b c\\n' | awk '{ \$1 = \"\"; print; print NF }'"
same awk-field-numeric-assign "awk 'BEGIN { \$0 = \"a b c\"; \$2 = 3.0; print; \$2 = 0.1 + 0.2; print; \$1 *= 2; print }'"
same awk-dollar0-assign "printf 'a b\\n' | awk '{ \$0 = \"x y z\"; print NF, \$2; \$0 = \"\"; print NF }'"
same awk-dollar-expr "printf 'a b c\\n' | awk '{ i = 1; print \$(i+1), \$NF, \$(NF-1), \$i++ \$i }'"
same awk-dollar-incr "awk 'BEGIN { \$0 = \"3 4\"; print \$1++, \$1, ++\$2, \$0; print \$NF-- , \$0 }'"
same awk-field-negative "awk 'BEGIN { print \$(-1) }' 2>/dev/null || echo failed"
same awk-fs-change-next-record "printf 'a:b\\nc:d\\n' | awk '{ FS = \":\"; print \$1 }'"
same awk-fs-resplit "printf 'a b:c\\n' | awk '{ FS = \":\"; \$0 = \$0; print \$1 }'"
same awk-fs-single-space "printf '  a   b  \\n' | awk -F' ' '{ print NF, \$1 }'; printf ' a  b \\n' | awk -F'[ ]' '{ print NF }'"
same awk-fs-two-spaces "printf ' a  b \\n' | awk -F'  ' '{ print NF \"[\" \$1 \"]\" }'"
same awk-fs-multichar "printf 'aXXbXc\\n' | awk -FXX '{ print NF, \$2 }'"
same awk-fs-empty-fields "printf 'a,b,,d\\n' | awk -F, '{ print NF; for (i = 1; i <= NF; i++) printf \"[%s]\", \$i; print \"\" }'"
same awk-rs-char "printf 'axbxc' | awk 'BEGIN { RS = \"x\" } { print NR \":\" \$0 }'"
same awk-rs-no-trailing-newline "printf 'a\\nb' | awk '{ print NR \":\" \$0 }'"
same awk-rs-paragraph "awk 'BEGIN { RS = \"\" } { print NR \": \" \$1 \"|\" \$NF \"|\" NF }' paras.txt"
same awk-rs-paragraph-leading "printf '\\n\\n\\na b\\nc\\n\\n\\nd\\n\\n' | awk 'BEGIN { RS = \"\"; FS = \":\" } { print NR \":\" \$1 \"|\" NF }'"
same awk-empty-lines "printf '\\n\\na\\n' | awk '{ print NF }'"
same awk-nr-fnr "awk '{ print FILENAME, NR, FNR }' left.txt right.txt"
same awk-filename-begin-end "awk 'BEGIN { print \"[\" FILENAME \"]\" } END { print FILENAME }' left.txt"
same awk-ofs-ors "awk 'BEGIN { OFS = \":\"; ORS = \";\" } { print \$1, \$2 } END { printf \"\\n\" }' left.txt"
same awk-ofs-dollar0 "printf 'a b c\\n' | awk -v OFS=: '{ print \$1, \$2; \$1 = \$1; print; print \$0 }'"
# patterns
same awk-range "printf 'a\\nstart\\nb\\nend\\nc\\nstart end\\nd\\n' | awk '/start/,/end/ { print \"r\", \$0 }'"
same awk-range-nr "awk 'NR == 2, NR == 4 { print NR, \$1 } NR == 4, /nomatch/ { print \"open\", \$1 }' emp.txt"
same awk-pattern-expr "awk 'NR % 2 { print \$1 } \$3 > 85 && \$2 == \"ops\" { print \"big ops\", \$1 }' emp.txt"
same awk-pattern-strnum "printf '1\\n0\\n\\nx\\n0.0\\n' | awk '\$1 { print \"t:\" \$0 } !\$1 { print \"f:\" \$0 }'"
same awk-pattern-negated-regex "awk '!/e/' words.txt"
same awk-pattern-dynamic-regex "awk -v re='^[ab]' '\$0 ~ re { print \$1 } \$1 !~ re { print \"no\", \$1 }' emp.txt"
same awk-multiple-begin-end "awk 'BEGIN { print \"a\" } BEGIN { print \"b\" }; END { print \"c\" } END { print \"d\" }' < /dev/null"
# expressions and conversions
same awk-arith "awk 'BEGIN { print 1 + 2 * 3, 7 / 2, 7 % 3, -7 % 3, 10.5 % 3, 2 ^ 10, 2 ^ 3 ^ 2, -2 ^ 2, 2 ^ -1, 100 / 3 * 3 }'"
same awk-precedence "awk 'BEGIN { print 1 - 1 \" \" 2, 1 \" \" -1, 2 -1 \"x\", \"a\" (-1), !0 + 1, -\"3\" + 1, 1 < 2, 2 < 1 }'"
same awk-concat-number "awk 'BEGIN { x = 0.1; print x \"\", 1e6 \"\", 3.0 \"\", 1/3 \"\", 100000 * 100000, 2^53, 1e30 }'"
same awk-convfmt-ofmt "awk 'BEGIN { CONVFMT = \"%.2f\"; OFMT = \"%.3f\"; x = 3.14159; print x; print x \"\"; a[x] = 1; for (k in a) print k; print 17, 17 \"\"; printf \"%s\\n\", x }'"
same awk-convfmt-int "awk 'BEGIN { CONVFMT = \"%d\"; x = 3.9; print x \"\"; CONVFMT = \"%.3e\"; print 1234.5 \"\"; OFMT = \"%x\"; print 255.5 }'"
same awk-compare-rules "printf '10 9 abc 0 0.0 10.0\\n' | awk '{ print (\$1 < \$2), (\$1 < \"9\"), (\$1 \"\" < \$2), (\$3 == 0), (\$4 == 0), (\$4 == \"\"), (\$5 == 0), (\$5 == \"\"), (\$6 == 10), (\$6 == \"10\") }'"
same awk-compare-constants "awk 'BEGIN { print (\"10\" < \"9\"), (10 < 9), (\"abc\" < 1), (\"a\" < \"b\"), (1 == 1.0), (\"1\" == 1), (\"1.0\" == 1), (\"Z\" < \"a\"), (2 < 10), (\"2\" < \"10\") }'"
same awk-uninit "awk 'BEGIN { print x + 0, \"[\" x \"]\", length(x), -x, !x; if (x == 0 && x == \"\") print \"both\"; print (x < 1), (x < \"a\") }'"
same awk-nonexistent-field "printf '1\\n' | awk '{ print (\$9 == 0), (\$9 == \"\"), length(\$9); y = \$9; print (y == 0), (y == \"\") }'"
same awk-strnum-copy "printf '10\\n' | awk '{ x = \$1; print (x < 9), (x == \"10\"), (x == 10.0) }'"
same awk-string-to-number "awk 'BEGIN { print \"3x\" + 0, \" 12 \" + 0, \"1e3\" + 0, \".5\" + 0, \"abc\" + 0, \"-7\" + 0, \"+4\" + 0, \"1e\" + 0, \"1.5.5\" + 0 }'"
same awk-number-literals "awk 'BEGIN { print 1., .5e1, 1e, 010, 1.5.5, 1e+2, 0.1 + 0.2 }'"
same awk-ternary "awk 'BEGIN { x = 5; print (x > 3 ? \"big\" : \"small\"); y = x > 3 ? \"b\" : \"s\"; print y; print 1 ? 2 : 3 ? 4 : 5, 0 ? 2 : 0 ? 4 : 5 }'"
same awk-logical "awk 'BEGIN { print 1 || 0 && 0, !1, !\"\", !\"a\", !\"0\", (0 || \"\"), (1 && \"x\"); x = 0; if (x++ || x++) print x }'"
same awk-assign-ops "awk 'BEGIN { a = b = 3; print a, b; x = 5; y = 2; x += y -= 1; print x, y; z = 10; z -= 3; z *= 2; z /= 7; z %= 3; z ^= 3; print z }'"
same awk-incr "awk 'BEGIN { i = 5; print i++, i, ++i, i--, i, --i; a[1]++; print a[1]; x = y++; print x, y; n = 0; a[n++] = n; print a[0], n }'"
same awk-in-operator "awk 'BEGIN { a[\"k\"]; print \"k\" in a, (\"k\" in a) + 1, !(\"z\" in a); if ((\"q\") in a) print \"no\"; else print \"ok\" }'"
same awk-multidim "awk 'BEGIN { a[1,2] = 3; if ((1,2) in a) print \"yes\"; for (k in a) { split(k, p, SUBSEP); print p[1], p[2] }; print length(SUBSEP), (SUBSEP == \"\\034\"); SUBSEP = \":\"; b[\"x\",\"y\"] = 1; for (k in b) print k }'"
same awk-array-keys "awk 'BEGIN { a[\"01\"] = 1; a[1] = 2; print a[\"01\"], a[1], a[\"1\"], (01 in a); a[0.1 + 0.2] = 3; print a[\"0.3\"]; a[1e6] = 4; print a[\"1000000\"]; a[-0] = 5; print a[\"0\"] }'"
same awk-array-reference-creates "awk 'BEGIN { x[1]; y = x[2] \"\"; n = 0; for (k in x) n++; print n, (2 in x) }'"
same awk-delete "awk 'BEGIN { a[1] = 1; a[2] = 2; a[3] = 3; delete a[2]; n = 0; for (k in a) n++; print n, (2 in a), (1 in a); delete a; m = 0; for (k in a) m++; print m; a[\"x\"] = 1; print a[\"x\"] }'"
same awk-for-in-delete "awk 'BEGIN { for (i = 0; i < 5; i++) a[i] = i; for (k in a) delete a[k]; n = 0; for (k in a) n++; print n }'"
same awk-for-in-sorted "awk '{ c[\$2] += \$3 } END { for (d in c) print d, c[d] | \"sort\" }' emp.txt"
same awk-regex-match-op "awk 'BEGIN { x = \"A\"; print x ~ /a/, x ~ \"A\", \"ab\" ~ /^a/ && \"ab\" ~ /b\$/; r = \"^[0-9]+\$\"; print (\"123\" ~ r), (\"12a\" ~ r), (\"12a\" !~ r) }'"
same awk-regex-literals "awk 'BEGIN { print (\"a.c\" ~ \"a\\\\.c\"), (\"abc\" ~ \"a\\\\.c\"), (\"a/b\" ~ /a\\/b/), (\"a.b\" ~ /a\\.b/), (\"a+b\" ~ /a\\+b/), (\"aab\" ~ /a\\+b/), (\"tab\\there\" ~ /\\t/), (\"a|b\" ~ /a\\|b/), (\"ab\" ~ /a|b/), (\"aab\" ~ /a{2}/), (\"ab\" ~ /a{2}/), (\"\" ~ /^\$/), (\"x\" ~ \"\") }'"
same awk-regex-dynamic-escape "awk 'BEGIN { s = \"a.b\"; gsub(\".\", \"-\", s); print s; s = \"a.b\"; gsub(\"\\\\.\", \"-\", s); print s; s = \"a\\\\b\"; gsub(/\\\\/, \"/\", s); print s }'"
same awk-regex-classes "awk '/^[[:upper:]]/ { u++ } /^[[:lower:]]+\$/ { l++ } END { print u + 0, l + 0 }' case.txt"
same awk-regex-as-value "awk '{ n += /a/ } END { print n }' words.txt"
same awk-string-escapes "awk 'BEGIN { print \"a\\tb\\\\c\\\"d\\/e\\052f\"; print length(\"\\n\\r\\a\\b\\f\\v\") }'"
same awk-string-escape-unknown "awk 'BEGIN { print \"\\q\\.\" }' 2>/dev/null"
same awk-getline-plain "printf '1\\n2\\n3\\n4\\n' | awk 'BEGIN { while ((getline line) > 0 && line < 3) print \"begin\", line, NR } { print \"main\", \$0, NR, FNR } END { print (getline line), NR }'"
same awk-getline-in-rule "printf 'a\\nb\\nc\\n' | awk 'NR == 1 { getline; print \"after\", \$0, NR, NF; getline v; print v, NR, \$0 } END { print NR }'"
same awk-getline-file "awk 'BEGIN { while ((getline line < \"left.txt\") > 0) n++; close(\"left.txt\"); print n; getline x < \"left.txt\"; print x; getline < \"left.txt\"; print \$0, NF, NR }'"
same awk-getline-file-missing "awk 'BEGIN { print (getline line < \"/nonexistent/x\"); print (getline < \"nosuch\") }'"
same awk-getline-cmd "awk 'BEGIN { \"echo a b c\" | getline; print NF, \$2; \"echo 5\" | getline v; print v + 1; while ((\"printf \\\"x\\\\ny\\\\n\\\"\" | getline l) > 0) n++; print n }'"
same awk-getline-cmd-loop "awk 'BEGIN { cmd = \"sort -r\"; print \"b\" | cmd; print \"a\" | cmd; close(cmd); while ((\"cat words.txt\" | getline w) > 0) c++; print c }'"
same awk-getline-eof "awk 'BEGIN { getline; print \"[\" \$0 \"]\", NR }' < /dev/null"
same awk-getline-stdin-file "printf 'q\\n' | awk 'BEGIN { getline l < \"-\"; print l }'"
# output
same awk-print-parens "awk 'BEGIN { print(\"a\", \"b\"); print (1)(2); print (1), (2); print; print \"\"; printf(\"%d\\n\", 3) }'"
same awk-print-redirect "awk '{ print \$1 > \"o1\"; print \$2 >> \"o2\" } END { close(\"o1\"); print \"tail\" >> \"o1\" }' left.txt; cat o1 o2"
same awk-print-redirect-trunc-once "awk 'BEGIN { print \"a\" > \"o\"; print \"b\" > \"o\"; close(\"o\"); print \"c\" >> \"o\"; close(\"o\"); print \"d\" > \"o\" }'; cat o"
same awk-print-redirect-concat "awk 'BEGIN { print \"ab\" > \"f\" \".txt\"; print 1 > 2 }'; cat f.txt 2; ls f.txt 2"
same awk-print-pipe "awk '{ print \$1 | \"sort -r\" } END { close(\"sort -r\"); print \"done\" }' words.txt"
same awk-print-pipe-order "awk 'BEGIN { print \"a\"; print \"b\" | \"cat\"; close(\"cat\"); print \"c\"; print \"d\" | \"cat\"; print \"e\" }'"
same awk-print-pipe-stderr "awk 'BEGIN { print \"x\" | \"cat 1>&2\"; print \"y\" }' 2>/dev/null"
same awk-print-many-files "awk '{ print \$3 > (\$2 \".out\") } END { close(\"eng.out\"); close(\"ops.out\"); while ((getline l < \"eng.out\") > 0) print \"eng\", l }' emp.txt; cat ops.out qa.out"
same awk-print-stderr "awk 'BEGIN { print \"a\" > \"/dev/stderr\"; print \"b\" }' 2>&1"
same awk-print-devnull "awk 'BEGIN { print \"a\" > \"/dev/null\"; print \"b\" }'"
same awk-close-return "awk 'BEGIN { print \"x\" | \"cat >/dev/null\"; print close(\"cat >/dev/null\"); \"echo y\" | getline; print close(\"echo y\"); print \"q\" > \"ff\"; print close(\"ff\"); print close(\"ff\") }'"
same awk-system "awk 'BEGIN { print \"a\"; r = system(\"echo b\"); print \"c\", r; print (system(\"false\") != 0) }'"
same awk-printf-basic "awk 'BEGIN { printf \"%s=%d|%5.2f|%-5s|%05d|%x|%X|%o|%c%c|%e|%G|%i|%%|%u\\n\", \"x\", 42.9, 3.14159, \"ab\", 7, 255, 255, 8, 65, \"hello\", 1234.5, 0.00001, 7.9, 3 }'"
same awk-printf-flags "awk 'BEGIN { printf \"%5c|%-3c|%.3d|%+d|% d|%#o|%#x|%5s|%-5s|%.1s|%5.3s|%.0s|\\n\", \"x\", 65, 5, 5, 5, 8, 255, \"ab\", \"ab\", \"xyz\", \"abcdef\", \"abc\" }'"
same awk-printf-c "awk 'BEGIN { printf \"%c%c%c|\", 256 + 66, \"\", 0 }' | od -c | head -1"
same awk-printf-bignum "awk 'BEGIN { printf \"%d %d %d %x %o %u\\n\", 1e19, -1e19, 2147483648 * 4, 1e19, -8, -1 }'"
same awk-printf-floats "awk 'BEGIN { printf \"%.2e|%10.3f|%-10.2g|%G|%g|%g|%g|%e|%.10g\\n\", 12345.6789, 3.14159, 0.000123456, 1e-5, 100000, 1000000, 123456789, 0, 1/3 }'"
same awk-printf-star "awk 'BEGIN { printf \"%*d|%-*d|%.*f\\n\", 5, 3, 4, 2, 2, 3.14159 }'"
same awk-printf-strnum "printf '65 3.0\\n' | awk '{ printf \"%c %d %s %s\\n\", \$1, \$2, \$2, \$2 + 0 }'"
same awk-printf-extra-args "awk 'BEGIN { printf \"%s|%s\\n\", \"a\", \"b\", \"c\"; printf \"x\\n\", 1; printf \"%d%%\\n\", 50 }'"
same awk-printf-missing-arg "awk 'BEGIN { printf \"%s %s\\n\", \"a\" }' 2>/dev/null || echo failed"
same awk-printf-redirect "awk 'BEGIN { printf(\"%s\\n\", \"x\") > \"f\"; printf \"%d\\n\", 2 >> \"f\"; close(\"f\"); while ((getline l < \"f\") > 0) print \"[\" l \"]\" }'"
same awk-sprintf "awk 'BEGIN { s = sprintf(\"%03d-%s-%.2f-%5.1e\", 7, \"ab\", 2.345, 12345.678); print s; print sprintf(\"%%\"), sprintf(\"%c%c\", 104, \"i\"), sprintf(\"%5.2f|%-8.3s|\", 3.14159, \"abcdef\"), sprintf(\"%i\", -7.9), sprintf(\"%s\", 1/3), length(sprintf(\"%10s\", \"\")) }'"
same awk-print-numbers "awk 'BEGIN { print 1e6, 1e5 + 0.5, 123456789, 1234567.5, 0.000001, 1e-7, 100000000000000000000, 3.0 * 2, 1/4, 2/3, -0, 1e16, 123456789012345678 }'"
same awk-print-inf "awk 'BEGIN { print log(0), -log(0); printf \"%d %s\\n\", log(0), -log(0) }' 2>/dev/null"
# statements
same awk-if-else "awk 'BEGIN { if (1) if (0) print \"a\"; else print \"b\"; if (0) print \"c\"; else if (1) print \"d\"; else print \"e\"; if (0) { print \"f\" }
else { print \"g\" } ; if (1)
{ print \"h\" }
}'"
same awk-loops "awk 'BEGIN { do { i++ } while (i < 3); print i; for (;;) { if (++j > 4) break }; print j; while (k < 10) { k++; if (k % 2) continue; m += k }; print m; for (i = 0; i < 3; i++) ; print i; for (;;) break; while (0) print \"never\"; print \"end\" }'"
same awk-loops-nested-break "awk 'BEGIN { for (i = 0; i < 3; i++) { for (j = 0; j < 3; j++) { if (j == 1) break; if (i == 1) continue; printf \"%d%d \", i, j } } print \"\" }'"
same awk-newlines "awk 'BEGIN { x = 1; if (x)
print \"a\"
else
print \"b\"
while (x < 3)
x++
print x
for (i = 0; i < 2; i++)
n++
print n
do
m++
while (m < 2)
print m
y = 1 +
2
print y
}' 2>/dev/null || echo failed"
same awk-newlines-ok "awk 'BEGIN { if (1 &&
1) print \"ok\"; print \"a\",
\"b\"; y = \"long\\
line\"; print y; z = (1 +
2); print z; a[1] = 1; for (k in a) print k
}
function f(a,
b) { return a + b }
BEGIN { print f(1,
2) }'"
same awk-comments "awk 'BEGIN { print 1 } # comment
# another
END { print 2 } # end' < /dev/null"
same awk-semicolons "awk 'BEGIN { print \"x\"
print \"y\" ; ; print \"z\"; }
END { print \"e\" }' < /dev/null"
same awk-next "printf 'a\\nb\\nc\\n' | awk '/b/ { next } { print } END { print NR }'"
same awk-next-in-function "printf 'a\\nb\\nc\\n' | awk 'function skip() { next } /b/ { skip(); print \"not here\" } { print }'"
same awk-nextfile "awk 'FNR == 1 { print FILENAME, \$0; nextfile } { print \"no\" } END { print NR }' left.txt right.txt"
same awk-next-in-begin "awk 'BEGIN { next }' 2>/dev/null || echo failed"
same awk-exit-code "awk 'BEGIN { exit 3 }'; echo rc=\$?; awk 'BEGIN { exit 300 }'; echo rc=\$?; awk 'BEGIN { exit \"3abc\" }'; echo rc=\$?"
same awk-exit-runs-end "printf '1\\n2\\n3\\n' | awk 'NR == 2 { exit 3 } END { print \"end\", NR; exit }'; echo rc=\$?; awk 'BEGIN { exit 1 } END { print \"end2\" }'; echo rc=\$?"
same awk-exit-in-end "awk 'END { print \"a\"; exit 4; print \"b\" } END { print \"c\" }' < /dev/null; echo rc=\$?"
same awk-exit-in-function "awk 'function f() { exit 4 } BEGIN { f(); print \"no\" } END { print \"end\" }'; echo rc=\$?"
same awk-return-outside "awk 'BEGIN { return }' 2>/dev/null || echo failed"
same awk-division-by-zero "awk 'BEGIN { print \"before\"; z = 0; print 1/z; print \"after\" }' 2>/dev/null || echo failed; awk 'BEGIN { x = 5; z = 0; x %= z }' 2>/dev/null || echo failed"
# functions
same awk-functions "awk 'function f(x) { return x * 2 } function g(a, b) { return a + b } BEGIN { print f(3), f(f(2)), f(\"4\") \"\", g(1), g(1, 2) }'"
same awk-function-noreturn "awk 'function noret(x) { x = 1 } BEGIN { v = noret(1); print \"[\" v \"]\" v + 0 }'"
same awk-function-recursion "awk 'function fact(n) { return n <= 1 ? 1 : n * fact(n - 1) } function fib(n) { if (n < 2) return n; return fib(n - 1) + fib(n - 2) } BEGIN { print fact(20), fib(20), fact(25) }'"
same awk-function-array-ref "awk 'function f(arr, i) { arr[\"y\"] = 2; i = 5; arr[\"x\"]++ } BEGIN { a[\"x\"] = 1; i = 1; f(a, i); print a[\"x\"], a[\"y\"], i }'"
same awk-function-untyped-array "awk 'function fill(a) { a[1] = 5 } function h(n, loc) { loc[n] = n; print loc[5] } BEGIN { fill(x); print x[1]; h(5) }'"
same awk-function-scalar-by-value "awk 'function f(s) { s = s \"x\"; return s } BEGIN { t = \"a\"; print f(t), t; print f(t t), t }'"
same awk-function-locals "awk 'function f(n, i, s) { for (i = 1; i <= n; i++) s = s i; return s } BEGIN { i = \"keep\"; print f(4), i, f(2) }'"
same awk-function-defined-later "awk 'BEGIN { print twice(21) } function twice(x) { return 2 * x }'"
same awk-function-array-then-scalar "awk 'function f(a) { a[1] = 1 } BEGIN { f(y); y = 1 }' 2>/dev/null || echo failed"
same awk-function-call-space "awk 'BEGIN { print length (\"abc\") }'"
same awk-function-too-many-args "awk 'function f(a) { return a } BEGIN { print f(1, 2) }' 2>/dev/null || echo failed"
# builtins
same awk-length "printf 'abc\\n' | awk '{ print length, length(), length(\$0), length \" x\", length + 1; print length(\"\"), length(12345), length(1/3), length(x), length(\" a \") }'"
same awk-substr "awk 'BEGIN { s = \"hello\"; print substr(s, 2, 3), substr(s, 4), substr(s, 1.5), substr(s, 2.5, 1.5), substr(s, 0, 2), substr(s, -1, 3), substr(s, 10) \"|\", substr(s, 2, -1) \"|\", substr(s, 2, 100), substr(12345, 2, 2), substr(s, \"2\"), substr(\"\", 1, 1) \"|\", substr(\"abc\", 3, 5), substr(\"abcdef\", 2.5, 2.5) }'"
same awk-index "awk 'BEGIN { print index(\"hello\", \"ll\"), index(\"hello\", \"z\"), index(\"abc\", \"\"), index(\"\", \"a\"), index(12345, 34), index(\"abc\", \"abcd\") }'"
same awk-split "awk 'BEGIN { n = split(\"a b  c\", arr); print n, arr[3]; n = split(\"a:b\", arr, \":\"); print n, arr[1]; n = split(\"\", arr); print n; n = split(\"a1b22c\", arr, /[0-9]+/); print n, arr[1], arr[2], arr[3]; n = split(\"  x  \", arr, \" \"); print n, arr[1]; n = split(\"a b\", arr, \"[ ]\"); print n; n = split(\":a:\", arr, \":\"); print n, \"[\" arr[1] \"]\", arr[2], \"[\" arr[3] \"]\"; n = split(\" a  b \", arr, / /); print n; n = split(\"3\", arr); print (arr[1] == 3), (arr[1] == \"3\"); n = split(\"abc\", arr, \"\"); print n, arr[1], arr[3] }'"
same awk-split-clears "awk 'BEGIN { arr[\"old\"] = 1; n = split(\"x y\", arr); c = 0; for (k in arr) c++; print n, c, (\"old\" in arr) }'"
same awk-sub-gsub "awk 'BEGIN { s = \"hello world\"; n = sub(/o/, \"[&]\", s); print n, s; n = gsub(/o/, \"\\\\&\", s); print n, s; s = \"aaa\"; print gsub(/a/, \"\\\\\\\\&\", s), s; s = \"aaa\"; gsub(/a/, \"\\\\\\\\\\\\&\", s); print s; s = \"x.y.z\"; gsub(/\\./, \",\", s); print s; s = \"aXbXXc\"; gsub(\"X+\", \"-\", s); print s; t = \"a&b\"; s = \"x\"; sub(/x/, t, s); print s }'"
same awk-gsub-empty-matches "awk 'BEGIN { x = \"abc\"; gsub(/b*/, \"-\", x); print x; y = \"abc\"; gsub(/x*/, \"-\", y); print y; s = \"abc\"; gsub(\"\", \"-\", s); print s; s = \"abc\"; gsub(/\$/, \"!\", s); print s; s = \"abc\"; gsub(/^/, \"!\", s); print s; s = \"aaa\"; print gsub(/a/, \"&&\", s), s }'"
same awk-gsub-backslashes "awk 'BEGIN { s = \"hello\"; gsub(/l/, \"\\\\\\\\&\", s); print s; s = \"hello\"; gsub(/l/, \"[\\\\&]\", s); print s; s = \"a\"; gsub(/a/, \"\\\\\\\\\\\\\\\\\", s); print s, length(s); s = \"aXb\"; gsub(\"X\", \"\\\\\\\\\", s); print s; s = \"q\"; gsub(/q/, \"\\\\n\", s); print s }'"
same awk-sub-dollar0 "printf 'a b a\\n' | awk '{ n = gsub(/a/, \"z\"); print n, \$0, \$3, NF; sub(/z/, \"y y\"); print NF, \$2; print sub(/nomatch/, \"x\"), \$0 }'"
same awk-sub-field-target "printf 'foo bar\\n' | awk '{ sub(/o+/, \"0\", \$1); print; print NF; gsub(/a/, \"A\", \$2); print \$0 }'"
same awk-sub-array-target "awk 'BEGIN { a[\"k\"] = \"xax\"; gsub(/x/, \"y\", a[\"k\"]); print a[\"k\"]; i = 0; b[0] = \"aa\"; gsub(/a/, \"b\", b[i++]); print b[0], i }'"
same awk-match "awk 'BEGIN { print match(\"foobar\", /o+/), RSTART, RLENGTH; print match(\"foobar\", \"z\"), RSTART, RLENGTH; print match(\"abc\", //), RSTART, RLENGTH; print match(\"aaa\", /a*/), RSTART, RLENGTH; print match(\"xaaa\", /a+/), RSTART, RLENGTH; print match(\"\", /x*/), RSTART, RLENGTH; r = \"b+\"; print match(\"abbbc\", r), RSTART, RLENGTH }'"
same awk-match-leftmost-longest "awk 'BEGIN { print match(\"xabcabcy\", /(abc)+/), RLENGTH; print match(\"ab\", /a|ab/), RLENGTH; s = \"foobar\"; sub(/o*/, \"X\", s); print s; s = \"baaac\"; sub(/a|aa|aaa/, \"X\", s); print s }'"
same awk-case "awk 'BEGIN { print tolower(\"ABC Def 1\"), toupper(\"abc Def\"), toupper(x) \"|\", tolower(1.5), toupper(123) + 1 }'"
same awk-math "awk 'BEGIN { print int(3.9), int(-3.9), int(\"12abc\"), int(-0.5), sqrt(16), exp(0), log(1), sin(0), cos(0), atan2(0, -1), atan2(1, 1), int(2^31), 2^31, int(1e18) }'"
same awk-math-float "awk 'BEGIN { printf \"%.5f %.5f %.5f %.5f %.5f\\n\", sqrt(2), exp(1), log(10), sin(1), cos(1) }'"
same awk-rand "awk 'BEGIN { srand(42); a = rand(); b = rand(); srand(42); c = rand(); print (a == c), (a != b), (a >= 0 && a < 1), (b >= 0 && b < 1), srand(7), srand(); for (i = 0; i < 100; i++) { r = rand(); if (r < 0 || r >= 1) bad++ } print bad + 0 }'"
same awk-srand-default-seed "awk 'BEGIN { print srand(1) }'"
# classic programs
same awk-wordcount "awk '{ for (i = 1; i <= NF; i++) c[\$i]++ } END { for (w in c) print w, c[w] | \"sort\" }' words.txt spaces.txt"
same awk-field-sums "awk '{ sum += \$3; if (\$3 > max) { max = \$3; who = \$1 } } END { printf \"total %d avg %.2f max %s %d\\n\", sum, sum / NR, who, max }' emp.txt"
same awk-join-files "awk 'NR == FNR { a[\$1] = \$2; next } \$1 in a { print \$1, a[\$1], \$2 } !(\$1 in a) { print \$1, \"-\", \$2 }' left.txt right.txt"
same awk-report-printf "awk 'BEGIN { printf \"%-8s %-5s %6s\\n\", \"NAME\", \"DEPT\", \"PAY\" } { printf \"%-8s %-5s %6.2f\\n\", \$1, \$2, \$3 } END { printf \"%-14s %6d\\n\", \"employees\", NR }' emp.txt"
same awk-csv-ish "awk -F, 'NR == 1 { for (i = 1; i <= NF; i++) h[i] = \$i; next } { for (i = 1; i <= NF; i++) printf \"%s=%s%s\", h[i], (\$i == \"\" ? \"NULL\" : \$i), (i < NF ? \";\" : \"\\n\") }' sales.csv"
same awk-reverse-fields "awk '{ for (i = NF; i > 0; i--) printf \"%s%s\", \$i, (i > 1 ? OFS : ORS) }' spaces.txt"
same awk-dedupe "awk '!seen[\$0]++' words.txt"
same awk-tac "awk '{ l[NR] = \$0 } END { for (i = NR; i > 0; i--) print l[i] }' words.txt"
same awk-group-by "awk '{ n[\$2]++; s[\$2] += \$3 } END { for (d in n) printf \"%s %d %.1f\\n\", d, n[d], s[d] / n[d] | \"sort\" }' emp.txt"
same awk-max-line "awk 'length > max { max = length; line = \$0 } END { print max, line }' spaces.txt"
same awk-paragraph-grep "awk 'BEGIN { RS = \"\"; ORS = \"\\n\\n\" } /two/' paras.txt"
same awk-transpose "printf '1 2 3\\n4 5 6\\n' | awk '{ for (i = 1; i <= NF; i++) m[NR, i] = \$i; if (NF > nf) nf = NF } END { for (i = 1; i <= nf; i++) { row = \"\"; for (j = 1; j <= NR; j++) row = row (j > 1 ? \" \" : \"\") m[j, i]; print row } }'"
same awk-number-lines "awk '{ printf \"%4d %s\\n\", NR, \$0 }' words.txt nums.txt"
same awk-sum-column-strnum "awk '{ s += \$1 } END { print s, s / NR }' nums.txt"
same awk-getline-cmd-date "awk 'BEGIN { \"echo 2024\" | getline yr; close(\"echo 2024\"); print (yr > 2000), yr + 1 }'"
same awk-big-input "seq 1 20000 | awk '{ s += \$1; n++ } END { print s, n, NR }'"
same awk-long-line "head -c 100000 /dev/zero | tr '\\0' 'x' | awk '{ print length(\$0), NF }'"
same awk-binary-safe "printf 'a\\0b\\n' | awk '{ print length(\$0) }'"
same awk-string-compare-locale-c "printf 'B\\na\\nA\\nb\\n' | awk '\$1 > \"A\" && \$1 < \"b\" { print }'"

# Choices that differ from gawk --posix (see README "Known limits") are pinned.
expect awk-posix-cmd-getline-nr '2 3
exit=0' "awk 'BEGIN { \"echo a\" | getline; \"echo b\" | getline v; print NR, NR + 1 }'"
expect awk-posix-system-status '3 0
exit=0' "awk 'BEGIN { print system(\"exit 3\"), system(\"true\") }'"
expect awk-posix-close-pipe-status '4
exit=0' "awk 'BEGIN { print \"x\" | \"cat >/dev/null; exit 4\"; print close(\"cat >/dev/null; exit 4\") }'"
expect awk-posix-error-exit-2 '2 2 2
exit=0' "awk 'BEGIN { print ( }' 2>/dev/null; a=\$?; awk 'BEGIN { z = 0; print 1 / z }' 2>/dev/null; b=\$?; awk 'BEGIN { \$(-1) }' 2>/dev/null; c=\$?; echo \$a \$b \$c"
expect awk-posix-length-array '3
exit=0' "awk 'BEGIN { a[1]; a[2]; a[\"x\"]; print length(a) }'"
expect awk-posix-fs-empty '3 b
exit=0' "printf 'abc\\n' | awk 'BEGIN { FS = \"\" } { print NF, \$2 }'"
expect awk-posix-hex-not-numeric '0 0 1
exit=0' "printf '0x1A\\n' | awk '{ print \$1 + 0, (\$1 == 26), (\$1 < 3) }'"
expect awk-posix-srand-first '1 42
exit=0' "awk 'BEGIN { print srand(42), srand() }'"

REFPATH=""

same awk-bracket-slash 'awk '"'"'BEGIN { print ("/"~/[/]/), ("]"~/[]/]/), ("/"~/[^]/]/), ("/"~/[[:alpha:]/]/), ("x"~/[[:alpha:]/]/), ("/"~/[/]$/), 8/2 }'"'"

# GNU extensions use gawk without the compatibility flag.
printf '#!/bin/sh\nexec gawk "$@"\n' > "$W/refbin/awk"
REFPATH="$W/refbin:"
same awk-gensub 'awk '"'"'BEGIN { t="abc 12 ab 34"; print gensub(/([a-z]+) ([0-9]+)/,"<\\2:\\1:&: \\0>","g",t); print gensub(/[a-z]+/,"X",2,t),t; print gensub(/(a)?b/,"<\\1,\\7>","G","b ab"); print gensub(//,"X","g","abc"); print gensub(/a/,"X",10,"abc") }'"'"''
same awk-gensub-record 'printf "a b a\nc\n" | awk '"'"'{ print gensub(/a/,"z",2),$0; print gensub(/a/,"<\\q\\&\\>","g") }'"'"''
same awk-strftime 'TZ=EST5 awk '"'"'BEGIN { print strftime("%F %T %Z %z",0); print strftime("%F %T %Z %z",-1,1); print "[" strftime("",0) "]"; print (systime() > 0); print (length(strftime()) > 10) }'"'"''
same awk-procinfo-strftime 'TZ=UTC0 awk '"'"'BEGIN { print PROCINFO["strftime"]; PROCINFO["strftime"]="tag"; print strftime(), strftime("%Y",0,1); PROCINFO["strftime"]=""; print "[" strftime() "]"; delete PROCINFO["strftime"]; print (strftime() ~ /[0-9][0-9][0-9][0-9]$/), ("strftime" in PROCINFO) }'"'"''
same awk-fflush 'awk '"'"'BEGIN { print "first" > "seen"; print fflush("seen"); getline s < "seen"; print s; print "second" > "seen"; print fflush(""); print "stdout"; print fflush(); print fflush("/dev/stderr"); print fflush("absent") }'"'"' 2>/dev/null'

same awk-file-hooks 'awk '"'"'BEGINFILE {print "begin", FILENAME,FNR,"[" $0 "]",NF; if (ERRNO != "") { print ERRNO; nextfile }} ENDFILE {print "end",FILENAME,FNR,$0} {print NR,$0; nextfile}'"'"' left.txt /dev/null absent-file right.txt'
same awk-file-hooks-getline 'awk '"'"'BEGIN { getline line; print line,NR } BEGINFILE {print "first",FILENAME} ENDFILE {print "last",FILENAME,FNR} {print $0} END {print NR}'"'"' left.txt right.txt'
same awk-file-hooks-only 'awk '"'"'BEGINFILE {print FILENAME,FNR,mode; nextfile} ENDFILE {print "done",FNR}'"'"' mode=one left.txt mode=two right.txt'
same awk-file-hooks-exit 'awk '"'"'BEGINFILE {print FILENAME; exit 7} ENDFILE {print "unexpected"} END {print "end", NR}'"'"' left.txt; echo $?'
same awk-file-hooks-exit-getline 'awk '"'"'BEGIN { getline line; print "unexpected" } BEGINFILE { exit 6 } END { print "end", NR }'"'"' left.txt; echo $?'

same awk-regexp-records 'printf "::a:b:::c::tail" | awk '"'"'BEGIN { RS="::+" } { print NR, "[" $0 "]", "[" RT "]" }'"'"''
expect awk-regexp-record-ignores-empty-matches '[ab] [X]
[c] [XX]
[d] []
exit=0' 'printf "abXcXXd" | awk '"'"'BEGIN { RS="X*" } {print "[" $0 "]", "[" RT "]"}'"'"''
same awk-regexp-record-anchors 'printf "ABAB\nZZ" | awk '"'"'BEGIN { RS="^AB|ZZ$" } { print "[" $0 "]", "[" RT "]" }'"'"''
same awk-regexp-record-boundary 'awk '"'"'BEGIN { for(i=0;i<65534;i++) printf "q"; printf "XYYYYend" }'"'"' | awk '"'"'BEGIN {RS="XYY+"} {print length($0), "["RT"]"}'"'"''
same awk-regexp-record-switch 'printf "a::b,c::d" | awk '"'"'BEGIN {RS="::"} {print $0,RT; RS=(NR%2 ? "," : "::")}'"'"''
same awk-regexp-record-getline 'printf "a::b::c" > input; awk '"'"'BEGIN {RS="::"; while ((getline v < "input") > 0) print v, "["RT"]"; close("input")}'"'"''

same awk-power-operator 'awk '"'"'BEGIN { x=2; x**=3; print 2**3**2, x, -2**2, 2**-1 }'"'"''
same awk-program-fragment-order 'printf "BEGIN { print 2 }\n" > fragment; awk --source '"'"'BEGIN {print 1}'"'"' --file fragment -e '"'"'BEGIN {print 3}'"'"''
same awk-ignorecase-dynamic 'printf "xAayBBz" | awk '"'"'BEGIN { IGNORECASE=1; RS="A+|B+" } {print $0,RT} END { print ("a"=="A"), ("a"~/A/), ("a"~"A"), index("ba", "A"); IGNORECASE=0; print ("a"=="A"), ("a"~/A/), ("a"~"A") }'"'"''
same awk-ignorecase-utf8 'printf "firstÉÉsecond\n" | LC_ALL=C.UTF-8 awk '"'"'BEGIN { IGNORECASE=1; FS="é+" } {print NF,$1,$2,("É"=="é"),("é"~/É/),index("xé", "É")}'"'"''
expect awk-locale-relational '1 0
exit=0' 'LC_ALL=de_DE.UTF-8 awk '"'"'BEGIN { print ("ä" < "z"), ("ä" == "a") }'"'"''
same awk-ignorecase-named-classes 'awk '"'"'BEGIN { IGNORECASE=1; print ("a"~/[[:upper:]]/),("A"~/[[:lower:]]/),("9"~/[[:upper:]]/) }'"'"''
REFPATH=""
