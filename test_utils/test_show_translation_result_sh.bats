#!/usr/bin/env bats

# Write a sacrebleu result file with the given score
write_result() {
    mkdir -p "$(dirname "$1")"
    printf '%s\n' \
        'Case insensitive BLEU result (single-reference)' \
        '[' \
        '{' \
        ' "name": "BLEU",' \
        " \"score\": $2," \
        ' "signature": "nrefs:1|case:lc|eff:no|tok:13a|smooth:exp|version:2.0.0",' \
        ' "verbose_score": "40.0/15.0/7.0/3.0 (BP = 1.000 ratio = 1.000 hyp_len = 10 ref_len = 10)",' \
        > "$1"
}

setup() {
    tmpdir=$(mktemp -d)
    # An S2ST experiment (ASR-BLEU and ST subtask BLEU) and an ST one (BLEU)
    write_result "${tmpdir}/s2st/decode/test/score_asr_bleu/result.lc.txt" 11.1
    write_result "${tmpdir}/s2st/decode/test/score_st_subtask_bleu/result.lc.txt" 22.2
    write_result "${tmpdir}/st/decode/test/score_bleu/result.lc.txt" 33.3
    verbose="40.0/15.0/7.0/3.0 (BP = 1.000 ratio = 1.000 hyp_len = 10 ref_len = 10)"
}

# The results section: from the first "## " heading after the header
results() {
    printf '%s\n' "${output}" | sed -n '/^## [^E]/,$p'
}

@test "show_translation_result.sh: S2ST" {
    cd egs2/mini_an4/s2st1
    run scripts/utils/show_translation_result.sh --case lc "${tmpdir}/s2st"
    [ "${status}" -eq 0 ]
    expected="## s2st

### ASR-BLEU

|dataset|score|verbose_score|
|---|---|---|
|decode/test|11.1|${verbose}|

### ST subtask BLEU

|dataset|score|verbose_score|
|---|---|---|
|decode/test|22.2|${verbose}|"
    [ "$(results)" = "${expected}" ]
}

@test "show_translation_result.sh: ST" {
    cd egs2/mini_an4/s2st1
    run scripts/utils/show_translation_result.sh --case lc "${tmpdir}/st"
    [ "${status}" -eq 0 ]
    expected="## st

### BLEU

|dataset|score|verbose_score|
|---|---|---|
|decode/test|33.3|${verbose}|"
    [ "$(results)" = "${expected}" ]
}

teardown() {
    rm -rf "${tmpdir}"
}
