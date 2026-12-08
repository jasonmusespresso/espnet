#!/usr/bin/env bash

# Copyright 2020 Johns Hopkins University (Shinji Watanabe)
#  Apache 2.0  (http://www.apache.org/licenses/LICENSE-2.0)

. ./path.sh || exit 1;
. ./cmd.sh || exit 1;
. ./db.sh || exit 1;

# general configuration
stage=0       # start from 0 if you need to start from data preparation
stop_stage=100
SECONDS=0
src_lang=es # ar ca cy de et es fa fr id it ja lv mn nl pt ru sl sv ta tr zh
version=c # c or t (please refer to cvss paper for details)
# CommonVoice is not distributed through a public URL anymore. Set this to the
# (time-limited, signed) link obtained after accepting the terms on
# https://commonvoice.mozilla.org/en/datasets to download it automatically,
# or see the message printed by local/download_commonvoice.sh.
cv_data_url=
# Where the source speech (Common Voice 4.0 clips) comes from:
#   covost2_hf: the copy of CoVoST 2 with audio on the Hugging Face Hub
#               (fixie-ai/covost2), which keeps the Common Voice MP3 files
#               of the CoVoST 2 splits and needs no manual download.
#   commonvoice: the Common Voice release itself (see cv_data_url).
src_audio=covost2_hf

 . utils/parse_options.sh || exit 1;

# base url for download cvss
cvss_data_url=https://storage.googleapis.com/cvss/cvss_${version}_v1.0/cvss_${version}_${src_lang}_en_v1.0.tar.gz


log() {
    local fname=${BASH_SOURCE[1]##*/}
    echo -e "$(date '+%Y-%m-%dT%H:%M:%S') (${fname}:${BASH_LINENO[0]}:${FUNCNAME[1]}) $*"
}

mkdir -p ${CVSS}
if [ -z "${CVSS}" ]; then
    log "Fill the value of 'CVSS' of db.sh"
    exit 1
fi

# Set bash to 'debug' mode, it will exit on :
# -e 'error', -u 'undefined variable', -o ... 'error in pipeline', -x 'print commands',
set -e
set -u
set -o pipefail

log "data preparation started"

if [ ${stage} -le 1 ] && [ ${stop_stage} -ge 1 ]; then
    log "stage1: Download data to ${CVSS}"
    log "Prepare source data from commonvoice 4.0 (${src_audio})"
    cv_dir="${CVSS}/commonvoice4/${src_lang}"
    if [ "${src_audio}" = covost2_hf ]; then
        if [ ! -f "${cv_dir}/validated.tsv" ]; then
            python3 local/covost2_hf_to_commonvoice.py --src_lang "${src_lang}" --dest "${cv_dir}"
        else
            log "${cv_dir}/validated.tsv exists. Skip the conversion of CoVoST 2."
        fi
    elif [ "${src_audio}" = commonvoice ]; then
        if ! local/download_commonvoice.sh \
            "${cv_dir}" "${src_lang}" cv-corpus-4-2019-12-10 "${cv_data_url}"; then
            log "Alternatively, set src_audio=covost2_hf to take the clips" \
                "from CoVoST 2 on the Hugging Face Hub."
            exit 1
        fi
    else
        log "Unknown src_audio: ${src_audio}"
        exit 1
    fi
    mkdir -p ${CVSS}/${src_lang}_en-${version}
    local/download_and_untar.sh ${CVSS}/${src_lang}_en-${version} ${cvss_data_url} cvss_${version}_${src_lang}_en_v1.0.tar.gz
fi

if [ ${stage} -le 2 ] && [ ${stop_stage} -ge 2 ]; then
    log "stage2: Preparing data for commonvoice and cvss"
    ### Task dependent. You have to make data the following preparation part by yourself.
    for part in "train" "test" "dev"; do

        log "Prepare Commonvoice ${part}"
        if [ "${part}" = train ]; then
            local/cv_data_prep.pl \
                "${CVSS}/commonvoice4/${src_lang}" \
                validated data/"validated_${src_lang}" ${src_lang}
            mv data/"validated_${src_lang}" data/train_"${src_lang}"
        else
            local/cv_data_prep.pl \
                "${CVSS}/commonvoice4/${src_lang}" \
                ${part} data/"${part}_${src_lang}" ${src_lang}
        fi

        log "Prepare CVSS ${part}"
        python local/cvss_data_prep.py \
            --datadir "${CVSS}/${src_lang}_en-${version}" \
            --subset ${part} \
            --dest data/"${part}_${src_lang}" \
            --src_lang ${src_lang}

        ln -sf text.en data/"${part}_${src_lang}"/text
        ln -sf wav.scp.en data/"${part}_${src_lang}"/wav.scp

        utt_extra_files="wav.scp.${src_lang} wav.scp.en text.${src_lang} text.en"
        utils/fix_data_dir.sh --utt_extra_files "${utt_extra_files}" data/${part}_${src_lang}
    done
fi

log "Successfully finished. [elapsed=${SECONDS}s]"
