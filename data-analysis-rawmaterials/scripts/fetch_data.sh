#!/bin/bash
# ============================================
# Dashboard Magazynu Surowców — Pobieranie danych
# Baza: CRM (e5-mariadb)
# ============================================

MYSQL="/opt/homebrew/Cellar/mysql-client/9.6.0/bin/mysql"
CONN="-h 192.168.6.3 -P 3306 -u readonly -pai43298jijh --default-character-set=utf8 crm"
DATA_DIR="$(dirname "$0")/../data"
mkdir -p "$DATA_DIR"

echo "🔄 Pobieranie danych magazynu surowców..."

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

# ─── 1. Stan magazynowy surowców ──────────────────────────────────────
echo "  → Stan magazynowy surowców..."
$MYSQL $CONN --batch --raw -e "
SELECT ss.product_id, ss.product_name, ss.product_code,
       ROUND(ss.quantity, 2) AS quantity,
       ROUND(ss.price, 4) AS unit_price,
       ROUND(ss.quantity * ss.price, 2) AS stock_value,
       COALESCE(p.reorder_level, 0) AS reorder_level,
       COALESCE(p.vendor_name, '') AS vendor_name,
       COALESCE(p.lead_time, 0) AS lead_time,
       COALESCE(p.usage_unit_name, '') AS unit,
       COALESCE(p.purchase_price, ss.price) AS purchase_price
FROM ecmstockstates ss
LEFT JOIN ecmproducts p ON ss.product_id = p.id
WHERE ss.deleted=0
  AND ss.stock_name LIKE '%urowce%'
  AND ss.quantity > 0
ORDER BY stock_value DESC;" 2>/dev/null | q2j > "$DATA_DIR/stock.json"

# ─── 2. KPI ───────────────────────────────────────────────────────────
echo "  → KPI..."
$MYSQL $CONN --batch --raw -e "
SELECT
  (SELECT COUNT(*) FROM ecmstockstates ss
   WHERE ss.deleted=0 AND ss.stock_name LIKE '%urowce%' AND ss.quantity > 0) AS total_materials,
  (SELECT ROUND(SUM(ss.quantity * ss.price),2) FROM ecmstockstates ss
   WHERE ss.deleted=0 AND ss.stock_name LIKE '%urowce%') AS total_stock_value,
  (SELECT COUNT(DISTINCT po.parent_name) FROM ecmpurchaseorders po
   WHERE po.deleted=0 AND po.register_date >= DATE_SUB(NOW(), INTERVAL 12 MONTH)) AS active_suppliers_12m,
  (SELECT COUNT(*) FROM ecmpurchaseorders po
   WHERE po.deleted=0 AND MONTH(po.register_date)=MONTH(NOW()) AND YEAR(po.register_date)=YEAR(NOW())) AS orders_this_month,
  (SELECT ROUND(SUM(po.total_netto),2) FROM ecmpurchaseorders po
   WHERE po.deleted=0 AND MONTH(po.register_date)=MONTH(NOW()) AND YEAR(po.register_date)=YEAR(NOW())) AS spend_this_month,
  (SELECT ROUND(SUM(po.total_netto),2) FROM ecmpurchaseorders po
   WHERE po.deleted=0 AND YEAR(po.register_date)=YEAR(NOW())) AS spend_ytd;" 2>/dev/null | q2j_single > "$DATA_DIR/kpi.json"

# ─── 3. Top dostawcy (ostatnie 12 mies.) ──────────────────────────────
echo "  → Top dostawcy..."
$MYSQL $CONN --batch --raw -e "
SELECT po.parent_name AS supplier,
       COUNT(DISTINCT po.id) AS orders,
       ROUND(SUM(poi.total_netto),2) AS netto
FROM ecmpurchaseorderitems poi
JOIN ecmpurchaseorders po ON poi.ecmpurchaseorder_id = po.id
WHERE po.deleted=0 AND poi.deleted=0
  AND po.register_date >= DATE_SUB(NOW(), INTERVAL 12 MONTH)
  AND po.parent_name IS NOT NULL AND po.parent_name != ''
GROUP BY po.parent_name
ORDER BY netto DESC LIMIT 20;" 2>/dev/null | q2j > "$DATA_DIR/suppliers.json"

# ─── 4. Miesięczny trend ZZ (ostatnie 18 mies.) ───────────────────────
echo "  → Trend ZZ miesięcznie..."
$MYSQL $CONN --batch --raw -e "
SELECT DATE_FORMAT(po.register_date,'%Y-%m') AS month,
       COUNT(DISTINCT po.id) AS orders,
       ROUND(SUM(po.total_netto),2) AS netto
FROM ecmpurchaseorders po
WHERE po.deleted=0
  AND po.register_date >= DATE_SUB(NOW(), INTERVAL 18 MONTH)
GROUP BY DATE_FORMAT(po.register_date,'%Y-%m')
ORDER BY month;" 2>/dev/null | q2j > "$DATA_DIR/purchases_monthly.json"

# ─── 5. Top zakupywane materiały (12 mies.) ───────────────────────────
echo "  → Top materiały..."
$MYSQL $CONN --batch --raw -e "
SELECT poi.code, TRIM(poi.name) AS material,
       ROUND(SUM(poi.quantity),0) AS total_qty,
       ROUND(SUM(poi.total_netto),2) AS total_netto,
       COUNT(DISTINCT po.id) AS orders,
       po.parent_name AS last_supplier
FROM ecmpurchaseorderitems poi
JOIN ecmpurchaseorders po ON poi.ecmpurchaseorder_id = po.id
WHERE po.deleted=0 AND poi.deleted=0
  AND po.register_date >= DATE_SUB(NOW(), INTERVAL 12 MONTH)
  AND poi.name IS NOT NULL AND poi.name != ''
GROUP BY poi.code, TRIM(poi.name), po.parent_name
ORDER BY total_netto DESC LIMIT 30;" 2>/dev/null | q2j > "$DATA_DIR/top_materials.json"

# ─── 6. Ostatnie ZZ (50 zamówień) ────────────────────────────────────
echo "  → Ostatnie ZZ..."
$MYSQL $CONN --batch --raw -e "
SELECT po.register_date, po.document_no, po.parent_name AS supplier,
       COALESCE(po.status,'') AS status,
       ROUND(po.total_netto,2) AS total_netto,
       po.delivery_date
FROM ecmpurchaseorders po
WHERE po.deleted=0 AND po.total_netto > 0
ORDER BY po.register_date DESC LIMIT 50;" 2>/dev/null | q2j > "$DATA_DIR/recent_orders.json"

# ─── 7. BOM / Receptury ───────────────────────────────────────────────
echo "  → BOM / Receptury..."
$MYSQL $CONN --batch --raw -e "
SELECT pc.code,
       TRIM(pc.name) AS component,
       pc.quantity,
       pc.quantity_recipe,
       TRIM(p.name) AS parent_product,
       p.code AS parent_code,
       COALESCE(ss.quantity, 0) AS stock_qty
FROM ecmproductcomponents pc
JOIN ecmproducts p ON pc.ecmproduct_id = p.id
LEFT JOIN ecmstockstates ss ON pc.ecmcomponent_id = ss.product_id
  AND ss.deleted=0 AND ss.stock_name LIKE '%urowce%'
WHERE pc.deleted=0 AND p.deleted=0
  AND pc.name IS NOT NULL AND pc.name != ''
ORDER BY p.name, pc.position
LIMIT 500;" 2>/dev/null | q2j > "$DATA_DIR/bom.json"

# ─── Bundle → data.js ─────────────────────────────────────────────────
echo "  → Generowanie data.js..."
python3 -c "
import json, datetime, os

data_dir = '$(realpath $(dirname "$0")/../data)'

def read(f):
    p = os.path.join(data_dir, f)
    for enc in ['utf-8', 'latin-1', 'cp1250']:
        try:
            content = open(p, encoding=enc).read().strip()
            if not content:
                return None
            return json.loads(content)
        except (UnicodeDecodeError, json.JSONDecodeError):
            continue
    print('WARN: could not read', f)
    return None

bundle = {
    'stock':              read('stock.json'),
    'kpi':                read('kpi.json'),
    'suppliers':          read('suppliers.json'),
    'purchases_monthly':  read('purchases_monthly.json'),
    'top_materials':      read('top_materials.json'),
    'recent_orders':      read('recent_orders.json'),
    'bom':                read('bom.json'),
    'meta': {'updated_at': datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S'), 'db': 'CRM (e5-mariadb)'},
}

js = 'window.RM_DATA = ' + json.dumps(bundle, ensure_ascii=False, indent=2) + ';'
out = os.path.join(data_dir, 'data.js')
open(out, 'w', encoding='utf-8').write(js)
print('data.js:', out, '(' + str(len(js)//1024) + ' KB)')
"

echo ""
echo "✅ Dane magazynu surowców pobrane!"
ls -lh "$DATA_DIR/"
