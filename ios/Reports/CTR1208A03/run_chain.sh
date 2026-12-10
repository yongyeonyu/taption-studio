#!/bin/zsh
# CTR1208A03: the remaining simulator checks and the merge gate, in order.
# Detached from the session so a dropped connection does not stop it.
WT=/Volumes/CTR1208A03/wt; R="$WT/ios/Reports/CTR1208A03"; SIM=A452D181-D3E8-487A-BAD5-FAC480FB156C
cd "$WT" || exit 1
step() { echo "== $(date '+%m-%d %H:%M:%S') $*" >> "$R/chain.progress"; }
rm -f "$R/ui-cohere-cohere.jsonl" "$R/ui-cohere-fallback.jsonl"
step caption-cohere; zsh $R/run_ui.sh ui-caption-cohere5 testAutoCaptionRunWithTheChosenEngine real cohere >> "$R/chain.out" 2>&1
step default-model; zsh $R/run_ui.sh ui-default-model2 testDefaultEngineModelDownloadsFromTheAutoCaptionMenu real >> "$R/chain.out" 2>&1
step corrupt
D="$(xcrun simctl get_app_container $SIM com.taption.studio data)/Library/Application Support/CohereTranscribeModels/cohere_transcribe_2_nano_q8"
F="$(find "$D" -type f -size +64c -size -200k | sort | head -1)"
if [[ -n "$F" ]]; then
  S1=$(stat -f %z "$F"); printf 'XXXXXXXX' | dd of="$F" bs=1 seek=16 conv=notrunc 2>/dev/null; S2=$(stat -f %z "$F")
  echo "corrupted ${F#$D/} size $S1 -> $S2" >> "$R/chain.progress"
else echo "no file to corrupt" >> "$R/chain.progress"; fi
step caption-fallback; zsh $R/run_ui.sh ui-caption-fallback testAutoCaptionRunWithTheChosenEngine real fallback >> "$R/chain.out" 2>&1
step delete; zsh $R/run_ui.sh ui-delete testNanoDeleteReturnsTheRowToDownload real >> "$R/chain.out" 2>&1
step full; zsh $R/run_full.sh full-merged3 >> "$R/chain.out" 2>&1
step done
