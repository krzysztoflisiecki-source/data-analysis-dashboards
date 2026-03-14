#!/bin/bash
# ============================================
# Dashboard E-commerce — Allegro + Temu
# ============================================

MYSQL="/opt/homebrew/Cellar/mysql-client/9.6.0/bin/mysql"
CONN_ALG="-h 192.168.6.3 -P 3306 -u readonly -pai43298jijh allegro"
CONN_TMU="-h 192.168.6.3 -P 3306 -u readonly -pai43298jijh temu_combined"
DATA_DIR="$(dirname "$0")/../data"
mkdir -p "$DATA_DIR"

echo "🛒 Pobieranie danych e-commerce (Allegro + Temu)..."

q2j() {
  python3 -c "
import sys, json
lines = sys.stdin.read().strip().split('\n')
if len(lines) < 2: print('[]'); exit()
headers = lines[0].split('\t')
rows = [dict(zip(headers, l.split('\t'))) for l in lines[1:] if l.strip()]
print(json.dumps(rows, ensure_ascii=False, indent=2))
"
}

q2j1() {
  python3 -c "
import sys, json
lines = sys.stdin.read().strip().split('\n')
if len(lines) < 2: print('{}'); exit()
headers = lines[0].split('\t')
row = dict(zip(headers, lines[1].split('\t')))
print(json.dumps(row, ensure_ascii=False, indent=2))
"
}

# ─── 1. Allegro — miesięczne P&L ─────────────────────────────────
echo "  → Allegro: miesięczny P&L..."
$MYSQL $CONN_ALG --batch --raw -e "
SELECT report_month as month,
       ROUND(revenue_netto_pln,2)            as revenue,
       ROUND(total_allegro_fees_netto_pln,2) as fees,
       ROUND(ads_cost_netto_pln,2)           as ads,
       ROUND(delivery_cost_netto_pln,2)      as delivery,
       ROUND(cogs_total_netto_pln,2)         as cogs,
       ROUND(profit_netto_pln,2)             as profit,
       ROUND(profit_margin_pct,2)            as margin_pct,
       qty_sold_total                        as qty,
       unique_offers_count                   as offers
FROM allegro_overall_dashboard
ORDER BY report_month;" 2>/dev/null | q2j > "$DATA_DIR/allegro_monthly.json"

# ─── 2. Allegro — top produkty (oba dostępne miesiące) ───────────
echo "  → Allegro: top produkty..."
$MYSQL $CONN_ALG --batch --raw -e "
SELECT sku, offer_name, subcategory,
       SUM(qty_sold)                              as qty,
       ROUND(SUM(revenue_netto_pln),2)            as revenue,
       ROUND(SUM(ads_cost_netto_pln),2)           as ads,
       ROUND(SUM(cogs_total_netto_pln),2)         as cogs,
       ROUND(SUM(profit_netto_pln),2)             as profit,
       ROUND(AVG(profit_margin_pct),2)            as margin_pct
FROM allegro_product_dashboard
WHERE sku IS NOT NULL AND sku != ''
GROUP BY sku, offer_name, subcategory
ORDER BY revenue DESC LIMIT 30;" 2>/dev/null | q2j > "$DATA_DIR/allegro_products.json"

# ─── 3. Allegro — top kategorie ──────────────────────────────────
echo "  → Allegro: kategorie..."
$MYSQL $CONN_ALG --batch --raw -e "
SELECT subcategory,
       COUNT(DISTINCT sku)                as produkty,
       SUM(qty_sold)                      as qty,
       ROUND(SUM(revenue_netto_pln),2)    as revenue,
       ROUND(SUM(profit_netto_pln),2)     as profit,
       ROUND(AVG(profit_margin_pct),2)    as margin_pct
FROM allegro_product_dashboard
WHERE subcategory IS NOT NULL AND subcategory != ''
GROUP BY subcategory ORDER BY revenue DESC LIMIT 20;" 2>/dev/null | q2j > "$DATA_DIR/allegro_categories.json"

# ─── 4. Allegro — breakdown kosztów ──────────────────────────────
echo "  → Allegro: breakdown kosztów..."
$MYSQL $CONN_ALG --batch --raw -e "
SELECT report_month,
       ROUND(revenue_netto_pln,2)              as revenue,
       ROUND(ABS(delivery_cost_netto_pln),2)   as delivery,
       ROUND(ABS(commission_cost_netto_pln),2) as commission,
       ROUND(ABS(ads_cost_netto_pln),2)        as ads,
       ROUND(cogs_total_netto_pln,2)           as cogs,
       ROUND(profit_netto_pln,2)               as profit
FROM allegro_overall_dashboard ORDER BY report_month;" 2>/dev/null | q2j > "$DATA_DIR/allegro_breakdown.json"

# ─── 5. Temu — miesięczne wg kraju ───────────────────────────────
echo "  → Temu: miesięczne wg kraju..."
$MYSQL $CONN_TMU --batch --raw -e "
SELECT DATE_FORMAT(date,'%Y-%m') as month,
       country,
       ROUND(SUM(revenue_pln),2)         as revenue,
       ROUND(SUM(profit_pln_final),2)    as profit,
       ROUND(AVG(margin_final),2)        as margin_pct,
       SUM(orders)                       as orders,
       SUM(products_sold)                as units
FROM combined_temu_finance_daily
GROUP BY DATE_FORMAT(date,'%Y-%m'), country
ORDER BY month, country;" 2>/dev/null | q2j > "$DATA_DIR/temu_monthly.json"

# ─── 6. Temu — ostatnie 30 dni dziennie ──────────────────────────
echo "  → Temu: ostatnie 30 dni..."
$MYSQL $CONN_TMU --batch --raw -e "
SELECT date, country,
       ROUND(revenue_pln,2)         as revenue,
       ROUND(profit_pln_final,2)    as profit,
       ROUND(margin_final,2)        as margin_pct,
       orders, products_sold        as units
FROM combined_temu_finance_daily
WHERE date >= DATE_SUB(NOW(), INTERVAL 30 DAY)
ORDER BY date, country;" 2>/dev/null | q2j > "$DATA_DIR/temu_daily.json"

# ─── 7. KPI — podsumowanie obu platform ──────────────────────────
echo "  → KPI łączne..."
$MYSQL $CONN_ALG --batch --raw -e "
SELECT
  (SELECT ROUND(SUM(revenue_netto_pln),2) FROM allegro_overall_dashboard
   WHERE report_month = DATE_FORMAT(NOW(),'%Y-%m')) as alg_cur_rev,
  (SELECT ROUND(SUM(revenue_netto_pln),2) FROM allegro_overall_dashboard
   WHERE report_month = DATE_FORMAT(DATE_SUB(NOW(),INTERVAL 1 MONTH),'%Y-%m')) as alg_prev_rev,
  (SELECT ROUND(SUM(profit_netto_pln),2) FROM allegro_overall_dashboard
   WHERE report_month = DATE_FORMAT(NOW(),'%Y-%m')) as alg_cur_profit,
  (SELECT ROUND(SUM(profit_netto_pln),2) FROM allegro_overall_dashboard
   WHERE report_month = DATE_FORMAT(DATE_SUB(NOW(),INTERVAL 1 MONTH),'%Y-%m')) as alg_prev_profit,
  (SELECT ROUND(AVG(profit_margin_pct),2) FROM allegro_overall_dashboard
   WHERE report_month = DATE_FORMAT(NOW(),'%Y-%m')) as alg_margin,
  (SELECT SUM(qty_sold_total) FROM allegro_overall_dashboard
   WHERE report_month = DATE_FORMAT(NOW(),'%Y-%m')) as alg_units,
  (SELECT COUNT(DISTINCT sku) FROM allegro_product_dashboard
   WHERE missing_sku=0) as alg_active_skus;" 2>/dev/null | q2j1 > "$DATA_DIR/kpi_allegro.json"

$MYSQL $CONN_TMU --batch --raw -e "
SELECT
  ROUND(SUM(CASE WHEN DATE_FORMAT(date,'%Y-%m')=DATE_FORMAT(NOW(),'%Y-%m') THEN revenue_pln ELSE 0 END),2) as temu_cur_rev,
  ROUND(SUM(CASE WHEN DATE_FORMAT(date,'%Y-%m')=DATE_FORMAT(DATE_SUB(NOW(),INTERVAL 1 MONTH),'%Y-%m') THEN revenue_pln ELSE 0 END),2) as temu_prev_rev,
  ROUND(SUM(CASE WHEN DATE_FORMAT(date,'%Y-%m')=DATE_FORMAT(NOW(),'%Y-%m') THEN profit_pln_final ELSE 0 END),2) as temu_cur_profit,
  ROUND(SUM(CASE WHEN DATE_FORMAT(date,'%Y-%m')=DATE_FORMAT(NOW(),'%Y-%m') THEN orders ELSE 0 END),2) as temu_cur_orders,
  COUNT(DISTINCT country) as temu_countries
FROM combined_temu_finance_daily;" 2>/dev/null | q2j1 > "$DATA_DIR/kpi_temu.json"

# ─── Bundle → data.js ─────────────────────────────────────────────
echo "  → Generowanie data.js..."
python3 -c "
import json, datetime, os
dd = '$(realpath $(dirname "$0")/../data)'
def rd(f):
    try: return json.load(open(os.path.join(dd,f),encoding='utf-8'))
    except: return None

bundle = {
    'allegro_monthly':    rd('allegro_monthly.json'),
    'allegro_products':   rd('allegro_products.json'),
    'allegro_categories': rd('allegro_categories.json'),
    'allegro_breakdown':  rd('allegro_breakdown.json'),
    'temu_monthly':       rd('temu_monthly.json'),
    'temu_daily':         rd('temu_daily.json'),
    'kpi_allegro':        rd('kpi_allegro.json'),
    'kpi_temu':           rd('kpi_temu.json'),
    'meta': {'updated_at': datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S')},
}
js = 'window.DASHBOARD_DATA = ' + json.dumps(bundle, ensure_ascii=False, indent=2) + ';'
open(os.path.join(dd,'data.js'),'w',encoding='utf-8').write(js)
print('data.js OK:', len(js)//1024, 'KB')
"

echo ""
echo "✅ Dane e-commerce pobrane! Pliki:"
ls -lh "$DATA_DIR/" | grep -v "^total"
