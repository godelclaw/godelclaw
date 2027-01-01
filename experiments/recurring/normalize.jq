# jq -sr -f normalize.jq trial.jsonl > measurements.tsv
# Retain all proposals (including malformed responses), no generated prose.
def row:
  [.model, (if .fixes and .letters then "numbers" elif .fixes then "repairs" elif .letters then "letters" else "plain" end), (.maxTokens // 80),
   (if .summary then "on" else "off" end), .layout, .pack, (.key | join("")),
   (.rows | map(.choices | join("")) | join(",")),
   (.rows | map(.finished | tostring) | join(",")), .elapsedNs,
   (.rows | map(.response.input) | add), (.rows | map(.response.output) | add)];
(["model","format","cap","reminder","layout","pack","key","votes","checked_ns",
  "elapsed_ns","input","output"], (map(row) | sort[])) | @tsv
