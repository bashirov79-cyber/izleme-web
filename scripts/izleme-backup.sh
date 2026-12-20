#!/bin/bash
# MEDİGROUP izləmə — bazanın gündəlik ehtiyat nüsxəsi (hostinqdə cron ilə, kompüterdən asılı deyil)
# Açar ayrıca faylda saxlanılır: ~/.izleme-backup/key (yalnız sahibi oxuya bilər, chmod 600) — bu fayl GitHub-a heç vaxt düşmür.
# Nəticə: ~/izleme-arxiv/izleme-YYYY-MM-DD.tar.gz — son 30 gün + hər ayın 1-i (12 ay) saxlanılır.
set -u
URL="https://spbcixurdzoitoeqjplr.supabase.co/rest/v1/rpc"
ANON="sb_publishable_yO4ZhGCxWNOGVIwqJGS9tQ_o6-sLrAV"
HOME_DIR="/home/medigroupaz"
CONF="$HOME_DIR/.izleme-backup"
OUT="$HOME_DIR/izleme-arxiv"
LOG="$CONF/log"
mkdir -p "$OUT" "$CONF"
# açar: cron əmrindəki IZLEME_KEY dəyişənindən və ya ~/.izleme-backup/key faylından
KEY="${IZLEME_KEY:-}"
[ -n "$KEY" ] || KEY=$(tr -d '\r\n ' < "$CONF/key" 2>/dev/null) || true
[ -n "${KEY:-}" ] || { echo "$(date '+%F %T') XƏTA: açar faylı yoxdur" >> "$LOG"; exit 1; }
TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT
DAY=$(date +%F)
D="$TMP/izleme-$DAY"; mkdir -p "$D"

rpc() { # $1 = funksiya, $2 = JSON parametrlər, $3 = çıxış faylı
  curl -fsS --max-time 120 -X POST "$URL/$1" -H "apikey: $ANON" -H "Authorization: Bearer $ANON" \
       -H "Content-Type: application/json" -d "$2" -o "$3"
}

if ! rpc backup_tables "{\"p_key\":\"$KEY\"}" "$D/_cedveller.json" 2>>"$LOG"; then
  echo "$(date '+%F %T') XƏTA: cədvəl siyahısı alınmadı" >> "$LOG"; exit 1
fi
TOTAL=0; BAD=""
for T in $(grep -o '"tbl" *: *"[A-Za-z0-9_]*"' "$D/_cedveller.json" | sed 's/.*"\([A-Za-z0-9_]*\)"$/\1/'); do
  OFF=0; PART=0
  while :; do
    F="$D/$T.$(printf %03d $PART).json"
    if ! rpc backup_export "{\"p_key\":\"$KEY\",\"p_table\":\"$T\",\"p_offset\":$OFF,\"p_limit\":2000}" "$F" 2>>"$LOG"; then
      BAD="$BAD $T"; break
    fi
    if [ "$(head -c 2 "$F")" = "[]" ]; then rm -f "$F"; break; fi
    OFF=$((OFF + 2000)); PART=$((PART + 1))
  done
  TOTAL=$((TOTAL + 1))
done
tar -czf "$OUT/izleme-$DAY.tar.gz.part" -C "$TMP" "izleme-$DAY" && mv -f "$OUT/izleme-$DAY.tar.gz.part" "$OUT/izleme-$DAY.tar.gz"
chmod 600 "$OUT/izleme-$DAY.tar.gz"
SIZE=$(du -h "$OUT/izleme-$DAY.tar.gz" | cut -f1)
if [ -n "$BAD" ]; then echo "$(date '+%F %T') DİQQƏT: $TOTAL cədvəl, alınmayanlar:$BAD ($SIZE)" >> "$LOG"
else echo "$(date '+%F %T') hazırdır: $TOTAL cədvəl, $SIZE" >> "$LOG"; fi
# köhnələri təmizlə: son 30 gün + hər ayın 1-i (12 ay) qalır
ls -1 "$OUT"/izleme-*.tar.gz 2>/dev/null | sort -r | awk 'NR>30' | while read -r f; do
  case "$f" in *-01.tar.gz) ;; *) rm -f "$f";; esac
done
ls -1 "$OUT"/izleme-*-01.tar.gz 2>/dev/null | sort -r | awk 'NR>12' | xargs -r rm -f
