#!/bin/bash
# ============================================
# Dashboard CRM (e5-mariadb) — Pobieranie danych
# Wersja: ROCZNA — 2024/2025/2026 z Twinpol
# ============================================

MYSQL="/opt/homebrew/Cellar/mysql-client/9.6.0/bin/mysql"
CONN="-h 192.168.6.3 -P 3306 -u readonly -pai43298jijh crm"
DATA_DIR="$(dirname "$0")/../data"
mkdir -p "$DATA_DIR"

echo "🔄 Pobieranie danych CRM (ujęcie roczne)..."

q2j() {
  python3 -c "
import sys, json
lines = sys.stdin.read().strip().split('\n')
if len(lines) < 2:
    print('[]'); exit()
headers = lines[0].split('\t')
rows = [dict(zip(headers, l.split('\t'))) for l in lines[1:] if l.strip()]
print(json.dumps(rows, ensure_ascii=False, indent=2))
"
}

q2j_single() {
  python3 -c "
import sys, json
lines = sys.stdin.read().strip().split('\n')
if len(lines) < 2:
    print('{}'); exit()
headers = lines[0].split('\t')
row = dict(zip(headers, lines[1].split('\t')))
print(json.dumps(row, ensure_ascii=False, indent=2))
"
}

# ─── 1. Roczne zestawienie (2022-2026) ───────────────────────────
echo "  → Roczne zestawienie..."
$MYSQL $CONN --batch --raw -e "
SELECT YEAR(register_date) as rok,
       COUNT(*) as ilosc_faktur,
       ROUND(SUM(total_netto),2) as netto,
       ROUND(SUM(total_brutto),2) as brutto,
       COUNT(DISTINCT parent_name) as klientow
FROM ecminvoiceouts
WHERE deleted=0 AND canceled=0 AND type='normal'
  AND YEAR(register_date) BETWEEN 2022 AND 2026
GROUP BY YEAR(register_date)
ORDER BY rok;" 2>/dev/null | q2j > "$DATA_DIR/annual.json"

# ─── 2. Kwartalne porównanie 2024 vs 2025 vs 2026 ────────────────
echo "  → Kwartalne porównanie..."
$MYSQL $CONN --batch --raw -e "
SELECT QUARTER(register_date) as kwartal,
       ROUND(SUM(CASE WHEN YEAR(register_date)=2024 THEN total_netto ELSE 0 END),2) as y2024,
       ROUND(SUM(CASE WHEN YEAR(register_date)=2025 THEN total_netto ELSE 0 END),2) as y2025,
       ROUND(SUM(CASE WHEN YEAR(register_date)=2026 THEN total_netto ELSE 0 END),2) as y2026
FROM ecminvoiceouts
WHERE deleted=0 AND canceled=0 AND type='normal'
  AND YEAR(register_date) IN (2024,2025,2026)
GROUP BY QUARTER(register_date)
ORDER BY kwartal;" 2>/dev/null | q2j > "$DATA_DIR/quarterly.json"

# ─── 3. Miesięczne porównanie 2024 vs 2025 vs 2026 ───────────────
echo "  → Miesięczne YoY..."
$MYSQL $CONN --batch --raw -e "
SELECT MONTH(register_date) as month_num,
       ROUND(SUM(CASE WHEN YEAR(register_date)=2024 THEN total_netto ELSE 0 END),2) as y2024,
       ROUND(SUM(CASE WHEN YEAR(register_date)=2025 THEN total_netto ELSE 0 END),2) as y2025,
       ROUND(SUM(CASE WHEN YEAR(register_date)=2026 THEN total_netto ELSE 0 END),2) as y2026
FROM ecminvoiceouts
WHERE deleted=0 AND canceled=0 AND type='normal'
  AND YEAR(register_date) IN (2024,2025,2026)
GROUP BY MONTH(register_date)
ORDER BY month_num;" 2>/dev/null | q2j > "$DATA_DIR/yoy.json"

# ─── 4. Top 20 klientów 2024 (Z Twinpol) ─────────────────────────
echo "  → Top klienci 2024..."
$MYSQL $CONN --batch --raw -e "
SELECT parent_name as name,
       COUNT(*) as inv,
       ROUND(SUM(total_netto),2) as netto
FROM ecminvoiceouts
WHERE deleted=0 AND canceled=0 AND type='normal'
  AND YEAR(register_date)=2024
GROUP BY parent_name ORDER BY netto DESC LIMIT 20;" 2>/dev/null | q2j > "$DATA_DIR/top_clients_2024.json"

# ─── 5. Top 20 klientów 2025 ─────────────────────────────────────
echo "  → Top klienci 2025..."
$MYSQL $CONN --batch --raw -e "
SELECT parent_name as name,
       COUNT(*) as inv,
       ROUND(SUM(total_netto),2) as netto
FROM ecminvoiceouts
WHERE deleted=0 AND canceled=0 AND type='normal'
  AND YEAR(register_date)=2025
GROUP BY parent_name ORDER BY netto DESC LIMIT 20;" 2>/dev/null | q2j > "$DATA_DIR/top_clients_2025.json"

# ─── 6. Top 20 klientów 2026 YTD ─────────────────────────────────
echo "  → Top klienci 2026 YTD..."
$MYSQL $CONN --batch --raw -e "
SELECT parent_name as name,
       COUNT(*) as inv,
       ROUND(SUM(total_netto),2) as netto
FROM ecminvoiceouts
WHERE deleted=0 AND canceled=0 AND type='normal'
  AND YEAR(register_date)=2026
GROUP BY parent_name ORDER BY netto DESC LIMIT 20;" 2>/dev/null | q2j > "$DATA_DIR/top_clients_2026.json"

# ─── 7. Top 20 produktów 2025 ────────────────────────────────────
echo "  → Top produkty 2025..."
$MYSQL $CONN --batch --raw -e "
SELECT i.code as product_code, i.name as product_name,
       ROUND(SUM(i.quantity),2) as total_qty,
       ROUND(SUM(i.total_netto),2) as netto,
       COUNT(DISTINCT i.ecminvoiceout_id) as inv
FROM ecminvoiceoutitems i
JOIN ecminvoiceouts inv ON i.ecminvoiceout_id = inv.id
WHERE i.deleted=0 AND inv.deleted=0 AND inv.canceled=0 AND inv.type='normal'
  AND YEAR(inv.register_date)=2025
  AND i.name IS NOT NULL AND i.name != ''
GROUP BY i.code, i.name ORDER BY netto DESC LIMIT 20;" 2>/dev/null | q2j > "$DATA_DIR/top_products_2025.json"

# ─── 8. Top 20 produktów 2024 ────────────────────────────────────
echo "  → Top produkty 2024..."
$MYSQL $CONN --batch --raw -e "
SELECT i.code as product_code, i.name as product_name,
       ROUND(SUM(i.quantity),2) as total_qty,
       ROUND(SUM(i.total_netto),2) as netto,
       COUNT(DISTINCT i.ecminvoiceout_id) as inv
FROM ecminvoiceoutitems i
JOIN ecminvoiceouts inv ON i.ecminvoiceout_id = inv.id
WHERE i.deleted=0 AND inv.deleted=0 AND inv.canceled=0 AND inv.type='normal'
  AND YEAR(inv.register_date)=2024
  AND i.name IS NOT NULL AND i.name != ''
GROUP BY i.code, i.name ORDER BY netto DESC LIMIT 20;" 2>/dev/null | q2j > "$DATA_DIR/top_products_2024.json"

# ─── 9. KPI ──────────────────────────────────────────────────────
echo "  → KPI..."
$MYSQL $CONN --batch --raw -e "
SELECT
  (SELECT ROUND(SUM(total_netto),2) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal' AND YEAR(register_date)=2026) as ytd_2026,
  (SELECT ROUND(SUM(total_netto),2) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal' AND YEAR(register_date)=2025) as total_2025,
  (SELECT ROUND(SUM(total_netto),2) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal' AND YEAR(register_date)=2024) as total_2024,
  (SELECT COUNT(*) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal' AND YEAR(register_date)=2025) as inv_2025,
  (SELECT COUNT(*) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal' AND YEAR(register_date)=2024) as inv_2024,
  (SELECT COUNT(*) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal' AND YEAR(register_date)=2026) as inv_2026,
  -- Przychód za te same miesiące 2025 co 2026 YTD (do porównania)
  (SELECT ROUND(SUM(total_netto),2) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal'
   AND YEAR(register_date)=2025
   AND MONTH(register_date) <= MONTH(NOW())) as ytd_2025_same_period,
  (SELECT COUNT(DISTINCT parent_name) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal' AND YEAR(register_date)=2025) as clients_2025,
  (SELECT COUNT(DISTINCT parent_name) FROM ecminvoiceouts
   WHERE deleted=0 AND canceled=0 AND type='normal' AND YEAR(register_date)=2024) as clients_2024,
  (SELECT ROUND(SUM(total_netto),2) FROM ecmquotes WHERE deleted=0 AND status='s30') as pipeline_value,
  (SELECT COUNT(*) FROM ecmquotes WHERE deleted=0) as total_quotes,
  (SELECT COUNT(*) FROM ecmproducts WHERE deleted=0) as total_products;" 2>/dev/null | q2j_single > "$DATA_DIR/kpi.json"

# ─── 10. Pipeline ofert ───────────────────────────────────────────
echo "  → Pipeline ofert..."
$MYSQL $CONN --batch --raw -e "
SELECT
  CASE status
    WHEN 'created'      THEN 'Nowe'
    WHEN 's10'          THEN 'W trakcie'
    WHEN 's30'          THEN 'Wysłane'
    WHEN 's40'          THEN 'Negocjacje'
    WHEN 's50'          THEN 'Zaakceptowane'
    WHEN 's70'          THEN 'Zamknięte'
    WHEN 'not_accepted' THEN 'Odrzucone'
    ELSE COALESCE(NULLIF(status,''),'Brak statusu')
  END as label,
  COUNT(*) as cnt,
  ROUND(SUM(total_netto),2) as netto
FROM ecmquotes WHERE deleted=0
GROUP BY status ORDER BY netto DESC;" 2>/dev/null | q2j > "$DATA_DIR/quotes_pipeline.json"

# ─── 11. Zamówienia zakupowe roczne ───────────────────────────────
echo "  → Zakupy roczne..."
$MYSQL $CONN --batch --raw -e "
SELECT YEAR(register_date) as rok,
       COUNT(*) as cnt,
       ROUND(SUM(total_netto),2) as netto
FROM ecmpurchaseorders WHERE deleted=0
  AND YEAR(register_date) BETWEEN 2022 AND 2026
GROUP BY rok ORDER BY rok;" 2>/dev/null | q2j > "$DATA_DIR/purchase_annual.json"

# ─── 12. Produkty nieużywane od 14 miesięcy ───────────────────
echo "  → Produkty nieużywane (14 mies.)..."
$MYSQL $CONN --batch --raw -e "
SELECT p.id AS product_id, p.name AS product_name, p.code AS product_code
FROM ecmproducts p
LEFT JOIN (
    SELECT DISTINCT ecmproduct_id
    FROM ecminvoiceoutitems
    JOIN ecminvoiceouts inv ON ecminvoiceoutitems.ecminvoiceout_id = inv.id
    WHERE inv.register_date >= DATE_SUB(NOW(), INTERVAL 14 MONTH) AND inv.deleted = 0
) inv_items ON p.id = inv_items.ecmproduct_id
LEFT JOIN (
    SELECT DISTINCT ecmproduct_id
    FROM ecmsaleitems
    JOIN ecmsales sa ON ecmsaleitems.ecmsale_id = sa.id
    WHERE sa.register_date >= DATE_SUB(NOW(), INTERVAL 14 MONTH) AND sa.deleted = 0
) sale_items ON p.id = sale_items.ecmproduct_id
LEFT JOIN (
    SELECT DISTINCT ecmproduct_id
    FROM ecmproductionitems
    JOIN ecmproduction prod ON ecmproductionitems.ecmproduction_id = prod.id
    WHERE prod.register_date >= DATE_SUB(NOW(), INTERVAL 14 MONTH) AND prod.deleted = 0
) production_items ON p.id = production_items.ecmproduct_id
WHERE p.deleted = 0
  AND inv_items.ecmproduct_id IS NULL
  AND sale_items.ecmproduct_id IS NULL
  AND production_items.ecmproduct_id IS NULL
ORDER BY p.name;" 2>/dev/null | q2j > "$DATA_DIR/unused_products.json"

# ─── Bundle → data.js ─────────────────────────────────────────────
echo "  → Generowanie data.js..."
python3 -c "
import json, datetime, os

data_dir = '$(realpath $(dirname "$0")/../data)'

def read(f):
    p = os.path.join(data_dir, f)
    try:
        return json.load(open(p, encoding='utf-8'))
    except Exception as e:
        return None

bundle = {
    'annual':            read('annual.json'),
    'quarterly':         read('quarterly.json'),
    'yoy':               read('yoy.json'),
    'top_clients_2024':  read('top_clients_2024.json'),
    'top_clients_2025':  read('top_clients_2025.json'),
    'top_clients_2026':  read('top_clients_2026.json'),
    'top_products_2024': read('top_products_2024.json'),
    'top_products_2025': read('top_products_2025.json'),
    'kpi':               read('kpi.json'),
    'quotes_pipeline':   read('quotes_pipeline.json'),
    'purchase_annual':   read('purchase_annual.json'),
    'unused_products':   read('unused_products.json'),
    'meta': {'updated_at': datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S'), 'db': 'CRM (e5-mariadb)'},
}

js = 'window.DASHBOARD_DATA = ' + json.dumps(bundle, ensure_ascii=False, indent=2) + ';'
out = os.path.join(data_dir, 'data.js')
open(out, 'w', encoding='utf-8').write(js)
print('data.js:', out, '(' + str(len(js)//1024) + ' KB)')
"

echo ""
echo "✅ Dane roczne CRM pobrane!"
ls -lh "$DATA_DIR/"
