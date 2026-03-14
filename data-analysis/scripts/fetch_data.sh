#!/bin/bash
# ============================================
# Dashboard Analityczny — Pobieranie danych
# ============================================

MYSQL="/opt/homebrew/Cellar/mysql-client/9.6.0/bin/mysql"
CONN="-h 192.168.6.3 -P 3306 -u readonly -pai43298jijh preDb_0dcc87940d3655fa574b253df04ca1c3"
DATA_DIR="$(dirname "$0")/../data"

mkdir -p "$DATA_DIR"

echo "🔄 Pobieranie danych z bazy..."

# ─── 1. Przychody miesięczne (24 miesiące) ───────────────────────────
echo "  → Przychody miesięczne..."
$MYSQL $CONN --batch --raw -e "
SELECT DATE_FORMAT(register_date, '%Y-%m') as month,
       COUNT(*) as invoice_count,
       ROUND(SUM(total_netto), 2) as netto,
       ROUND(SUM(total_brutto), 2) as brutto
FROM ecminvoiceouts
WHERE deleted=0 AND canceled=0 AND type='normal'
  AND register_date >= DATE_SUB(NOW(), INTERVAL 24 MONTH)
GROUP BY DATE_FORMAT(register_date, '%Y-%m')
ORDER BY month;" 2>/dev/null | python3 -c "
import sys, json
lines = sys.stdin.read().strip().split('\n')
headers = lines[0].split('\t')
rows = [dict(zip(headers, l.split('\t'))) for l in lines[1:] if l]
print(json.dumps(rows, ensure_ascii=False, indent=2))
" > "$DATA_DIR/monthly_revenue.json"

# ─── 2. Top 20 klientów (ostatnie 12 miesięcy) ───────────────────────
echo "  → Top klientów..."
$MYSQL $CONN --batch --raw -e "
SELECT parent_name as name,
       COUNT(*) as invoice_count,
       ROUND(SUM(total_netto), 2) as netto,
       ROUND(SUM(total_brutto), 2) as brutto
FROM ecminvoiceouts
WHERE deleted=0 AND canceled=0 AND type='normal'
  AND register_date >= DATE_SUB(NOW(), INTERVAL 12 MONTH)
GROUP BY parent_name
ORDER BY netto DESC LIMIT 20;" 2>/dev/null | python3 -c "
import sys, json
lines = sys.stdin.read().strip().split('\n')
headers = lines[0].split('\t')
rows = [dict(zip(headers, l.split('\t'))) for l in lines[1:] if l]
print(json.dumps(rows, ensure_ascii=False, indent=2))
" > "$DATA_DIR/top_clients.json"

# ─── 3. Top 20 produktów (ostatnie 12 miesięcy) ──────────────────────
echo "  → Top produktów..."
$MYSQL $CONN --batch --raw -e "
SELECT i.name as product_name,
       ROUND(SUM(i.quantity), 2) as total_qty,
       ROUND(SUM(i.total_netto), 2) as netto,
       ROUND(SUM(i.total_brutto), 2) as brutto,
       COUNT(DISTINCT i.ecminvoiceout_id) as invoice_count
FROM ecminvoiceoutitems i
JOIN ecminvoiceouts inv ON i.ecminvoiceout_id = inv.id
WHERE i.deleted=0 AND inv.deleted=0 AND inv.canceled=0 AND inv.type='normal'
  AND inv.register_date >= DATE_SUB(NOW(), INTERVAL 12 MONTH)
  AND i.name IS NOT NULL AND i.name != ''
GROUP BY i.name
ORDER BY netto DESC LIMIT 20;" 2>/dev/null | python3 -c "
import sys, json
lines = sys.stdin.read().strip().split('\n')
headers = lines[0].split('\t')
rows = [dict(zip(headers, l.split('\t'))) for l in lines[1:] if l]
print(json.dumps(rows, ensure_ascii=False, indent=2))
" > "$DATA_DIR/top_products.json"

# ─── 4. KPI bieżący miesiąc i poprzedni ─────────────────────────────
echo "  → KPI..."
$MYSQL $CONN --batch --raw -e "
SELECT
  -- Bieżący miesiąc
  (SELECT ROUND(SUM(total_netto),2) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal'
   AND DATE_FORMAT(register_date,'%Y-%m')=DATE_FORMAT(NOW(),'%Y-%m')) as current_month_netto,
  (SELECT COUNT(*) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal'
   AND DATE_FORMAT(register_date,'%Y-%m')=DATE_FORMAT(NOW(),'%Y-%m')) as current_month_invoices,
  -- Poprzedni miesiąc
  (SELECT ROUND(SUM(total_netto),2) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal'
   AND DATE_FORMAT(register_date,'%Y-%m')=DATE_FORMAT(DATE_SUB(NOW(),INTERVAL 1 MONTH),'%Y-%m')) as prev_month_netto,
  (SELECT COUNT(*) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal'
   AND DATE_FORMAT(register_date,'%Y-%m')=DATE_FORMAT(DATE_SUB(NOW(),INTERVAL 1 MONTH),'%Y-%m')) as prev_month_invoices,
  -- YTD 2025
  (SELECT ROUND(SUM(total_netto),2) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal'
   AND YEAR(register_date)=2025) as ytd_2025_netto,
  -- YTD 2024
  (SELECT ROUND(SUM(total_netto),2) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal'
   AND YEAR(register_date)=2024) as ytd_2024_netto,
  -- Aktywni klienci (ostatnie 12 mies.)
  (SELECT COUNT(DISTINCT parent_name) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal'
   AND register_date >= DATE_SUB(NOW(), INTERVAL 12 MONTH)) as active_clients_12m,
  -- Łączna liczba produktów
  (SELECT COUNT(*) FROM ecmproducts WHERE deleted=0) as total_products;" 2>/dev/null | python3 -c "
import sys, json
lines = sys.stdin.read().strip().split('\n')
headers = lines[0].split('\t')
row = dict(zip(headers, lines[1].split('\t')))
print(json.dumps(row, ensure_ascii=False, indent=2))
" > "$DATA_DIR/kpi.json"

# ─── 5. Porównanie rok do roku (miesięczne) ──────────────────────────
echo "  → Porównanie YoY..."
$MYSQL $CONN --batch --raw -e "
SELECT MONTH(register_date) as month_num,
       MONTHNAME(register_date) as month_name,
       ROUND(SUM(CASE WHEN YEAR(register_date)=2024 THEN total_netto ELSE 0 END),2) as y2024,
       ROUND(SUM(CASE WHEN YEAR(register_date)=2025 THEN total_netto ELSE 0 END),2) as y2025,
       ROUND(SUM(CASE WHEN YEAR(register_date)=2026 THEN total_netto ELSE 0 END),2) as y2026
FROM ecminvoiceouts
WHERE deleted=0 AND canceled=0 AND type='normal'
  AND YEAR(register_date) IN (2024,2025,2026)
GROUP BY MONTH(register_date), MONTHNAME(register_date)
ORDER BY month_num;" 2>/dev/null | python3 -c "
import sys, json
lines = sys.stdin.read().strip().split('\n')
headers = lines[0].split('\t')
rows = [dict(zip(headers, l.split('\t'))) for l in lines[1:] if l]
print(json.dumps(rows, ensure_ascii=False, indent=2))
" > "$DATA_DIR/yoy.json"

# ─── 6. Allegro orders miesięcznie ──────────────────────────────────
echo "  → Zamówienia Allegro..."
$MYSQL $CONN --batch --raw -e "
SELECT DATE_FORMAT(date_entered,'%Y-%m') as month,
       COUNT(*) as order_count
FROM allegro_orders
WHERE date_entered >= DATE_SUB(NOW(), INTERVAL 24 MONTH)
GROUP BY DATE_FORMAT(date_entered,'%Y-%m')
ORDER BY month;" 2>/dev/null | python3 -c "
import sys, json
lines = sys.stdin.read().strip().split('\n')
headers = lines[0].split('\t')
rows = [dict(zip(headers, l.split('\t'))) for l in lines[1:] if l]
print(json.dumps(rows, ensure_ascii=False, indent=2))
" > "$DATA_DIR/allegro.json"

# ─── Bundle all JSON into data.js (no CORS issues with file://) ──────
echo "  → Generowanie data.js..."
python3 -c "
import json, datetime, os

data_dir = '$(realpath $(dirname "$0")/../data)'

def read(f):
    p = os.path.join(data_dir, f)
    try:
        return json.load(open(p, encoding='utf-8'))
    except:
        return None

bundle = {
    'monthly_revenue': read('monthly_revenue.json'),
    'top_clients':     read('top_clients.json'),
    'top_products':    read('top_products.json'),
    'kpi':             read('kpi.json'),
    'yoy':             read('yoy.json'),
    'allegro':         read('allegro.json'),
    'meta':            {'updated_at': datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S')},
}

js = 'window.DASHBOARD_DATA = ' + json.dumps(bundle, ensure_ascii=False, indent=2) + ';'
open(os.path.join(data_dir, 'data.js'), 'w', encoding='utf-8').write(js)
print('data.js written:', os.path.join(data_dir, 'data.js'))
"

echo ""
echo "✅ Dane pobrane pomyślnie! Pliki zapisane w: $DATA_DIR"
ls -lh "$DATA_DIR/"
