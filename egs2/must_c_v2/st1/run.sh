#!/usr/bin/env bash
# Set bash to 'debug' mode, it will exit on :
# -e 'error', -u 'undefined variable', -o ... 'error in pipeline', -x 'print commands',
# set -e
# set -u
# set -o pipefail

src_lang=en
tgt_lang=de

train_set=train.en-${tgt_lang}
train_dev=dev.en-${tgt_lang}
test_set="tst-COMMON.en-${tgt_lang} tst-HE.en-${tgt_lang}"

st_config=conf/tuning/train_st_conformer.yaml
inference_config=conf/tuning/decode_st_conformer.yaml

src_nbpe=4000
tgt_nbpe=4000

# en-ja: its own training and decoding configs, the model of the best
# validation accuracy, and sacrebleu with the MeCab tokenizer for BLEU (which
# needs "pip install sacrebleu[ja]") and Asian-language support for TER.
tgt_lang_opts=()
if [ "${tgt_lang}" = ja ]; then
    st_config=conf/tuning/train_st_conformer_lr1e-3_ep50.yaml
    inference_config=conf/tuning/decode_st_conformer_minlen0.5_maxlen1.2.yaml
    tgt_lang_opts=(
        --inference_st_model valid.acc.best.pth
        --sacrebleu_opts "-tok ja-mecab -l en-ja --ter-asian-support"
    )
fi

# tc: truecase
# lc: lowercase
# lc.rm: lowercase with punctuation removal
src_case=lc.rm
tgt_case=tc

./st.sh \
    --local_data_opts "${tgt_lang}" \
    --audio_format "flac.ark" \
    --nj 40 \
    --inference_nj 40 \
    --audio_format "flac.ark" \
    --src_lang ${src_lang} \
    --tgt_lang ${tgt_lang} \
    --src_token_type "bpe" \
    --src_nbpe $src_nbpe \
    --tgt_token_type "bpe" \
    --tgt_nbpe $tgt_nbpe \
    --src_case ${src_case} \
    --tgt_case ${tgt_case} \
    --feats_type raw \
    --speed_perturb_factors "0.9 1.0 1.1" \
    --st_config "${st_config}" \
    --inference_config "${inference_config}" \
    --train_set "${train_set}" \
    --valid_set "${train_dev}" \
    --test_sets "${test_set}" \
    --src_bpe_train_text "data/${train_set}/text.${src_case}.${src_lang}" \
    --tgt_bpe_train_text "data/${train_set}/text.${tgt_case}.${tgt_lang}" \
    --lm_train_text "data/${train_set}/text.${tgt_case}.${tgt_lang}" \
    "${tgt_lang_opts[@]}" "$@"
