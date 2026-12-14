# เกณฑ์การแปลงข้อมูล (Transform criteria) — Starbucks Customer Ordering Patterns

เกณฑ์มี 2 ชนิด

- **กติกาการแปลง** คือสิ่งที่ต้องทำกับข้อมูล เขียนเป็น SQL ในไฟล์โมเดล
- **เงื่อนไขที่ผลลัพธ์ต้องผ่าน** คือสิ่งที่ใช้ตรวจว่าแปลงถูก ตรวจ 2 ทาง: `dbt test` ตรวจกฎของคอลัมน์ในชั้น warehouse: คีย์ไม่ซ้ำ ไม่ว่าง คีย์ใน fact มีอยู่ใน dimension และค่าของคอลัมน์ที่กำหนดต้องอยู่ในรายการที่อนุญาต (เขียนไว้ใน `models/warehouse/_warehouse.yml`) และ `python scripts/check_warehouse.py` ตรวจจำนวนแถวกับยอดขายเทียบกับต้นทาง

## ข้อมูลมาจาก 1 ระบบ

| | รายละเอียด |
|---|---|
| ไฟล์ | `starbucks_customer_ordering_patterns.csv` (1 ไฟล์) |
| จำนวนแถว | 100,000 (1 แถว = 1 ใบสั่งซื้อ) |
| จำนวนคอลัมน์ | 20 |
| ช่วงเวลา | 1 ม.ค. 2024 – 30 ธ.ค. 2025 |

ข้อมูลเป็นตารางเดียวที่รวมข้อมูลลูกค้า สาขา และใบสั่งซื้อไว้ด้วยกัน จึงต้องแยกเป็น dimension ในชั้น warehouse
ไฟล์ไม่มีรายการสินค้าแยกรายชิ้น `order_id` จึงไม่ซ้ำกันทั้งไฟล์ และใช้เป็นคีย์ของ fact ได้โดยตรง

## เกณฑ์ร่วมของทุกตาราง

| ชั้น | กติกาการแปลง | เงื่อนไขที่ต้องผ่าน |
|---|---|---|
| raw | เหมือนไฟล์ต้นทางทุกคอลัมน์ ไม่แก้ ไม่กรอง | จำนวนแถวเท่ากับไฟล์ CSV |
| staging | ชื่อคอลัมน์เป็นตัวเล็กแบบ snake_case (ต้นทางเป็นแบบนี้อยู่แล้ว ไม่ต้องเปลี่ยนชื่อ) · `order_date` เป็นชนิด `date` · `order_time` เป็นชนิด `time` · `is_rewards_member`, `has_food_item`, `order_ahead` เป็น `boolean` · ไม่ JOIN ไม่คำนวณ | คีย์หลักไม่ซ้ำและไม่ว่าง · จำนวนแถวเท่ากับตาราง raw |
| warehouse | dimension มี surrogate key ชื่อ `…_key` และเก็บรหัสต้นทาง `…_id` หรือค่าต้นทางไว้ · มีคอลัมน์ `insertion_timestamp` | `…_key` และรหัสต้นทางไม่ซ้ำและไม่ว่าง · จำนวนแถวตามที่กำหนด |

## ชั้น staging

| โมเดล | กติกาการแปลงเฉพาะตาราง | คีย์ที่ต้องไม่ซ้ำ | จำนวนแถว |
|---|---|---|---|
| `stg_orders` | คงทั้ง 20 คอลัมน์ · `order_date` (ข้อความ ปี-เดือน-วัน) → `date` · `order_time` (ข้อความ HH:MM) → `time` · `is_rewards_member`, `has_food_item`, `order_ahead` → `boolean` · `cart_size`, `num_customizations`, `customer_satisfaction` เป็นจำนวนเต็ม · `total_spend`, `fulfillment_time_min` เป็นทศนิยม | `order_id` | 100,000 |

ไม่ต้องตัดแถวซ้ำ เพราะตรวจแล้วไม่มีแถวซ้ำ และ `order_id` ไม่ซ้ำ

## ชั้น warehouse

| โมเดล | กติกาการแปลงเฉพาะตาราง | คีย์ที่ต้องไม่ซ้ำ | จำนวนแถว |
|---|---|---|---|
| `dim_customer` | `SELECT DISTINCT` จาก `stg_orders` เก็บ `customer_id`, `customer_age_group`, `customer_gender` · ไม่ใส่ `is_rewards_member` ในตารางนี้ (ดูหมายเหตุท้ายไฟล์) | `customer_key`, `customer_id` | 14,988 |
| `dim_store` | `SELECT DISTINCT` เก็บ `store_id`, `store_location_type`, `region` | `store_key`, `store_id` | 500 |
| `dim_channel` | ช่องทางสั่งซื้อ 4 ค่า: `Mobile App`, `Drive-Thru`, `In-Store Cashier`, `Kiosk` | `channel_key`, `order_channel` | 4 |
| `dim_drink_category` | หมวดเครื่องดื่ม 6 ค่า: `Refresher`, `Tea`, `Espresso`, `Frappuccino`, `Brewed Coffee`, `Other` | `drink_category_key`, `drink_category` | 6 |
| `dim_date` | 1 แถวต่อ 1 วัน ครบทุกวันของปี 2024–2025 (รวม 31 ธ.ค. 2025 ที่ไม่มีใบสั่งซื้อ) · `date_key` รูป YYYYMMDD · มี `year`, `quarter`, `month`, `month_name`, `day`, `day_of_week`, `is_weekend` | `date_key` | 731 |
| `dim_time` | 1 แถวต่อ 1 นาที ครบ 00:00–23:59 · `time_key` รูป HHMM (เช่น 0847) · มี `hour`, `minute`, `day_part` | `time_key` | 1,440 |
| `fact_orders` | จาก `stg_orders` · grain: 1 แถว = 1 ใบสั่งซื้อ · LEFT JOIN กับทุก dimension ด้วยรหัสต้นทาง แล้วเก็บเฉพาะ `…_key` | `order_id` | 100,000 |

เงื่อนไขเพิ่มของ `fact_orders`

- คีย์ทั้ง 6 คอลัมน์ (`order_date_key`, `order_time_key`, `customer_key`, `store_key`, `channel_key`, `drink_category_key`) ไม่มีค่าว่าง
- ใบสั่งซื้อต้องไม่หายไปตอน JOIN: ใช้ LEFT JOIN และจำนวนแถวหลัง JOIN ต้องเท่ากับ `stg_orders`
- `SUM(total_spend)` เท่ากับยอดที่คำนวณจากต้นทาง คือ 1,486,677.08
- `order_channel` ต้องเป็นหนึ่งใน 4 ค่าข้างต้น · `customer_satisfaction` ต้องเป็น 1–5 · `cart_size` ต้องเป็น 1–10
- ทุกคอลัมน์ไม่ว่าง (ต้นทางไม่มีค่าว่างเลย)

## กลุ่มคอลัมน์ของ fact_orders

| กลุ่ม | คอลัมน์ | ใช้ทำอะไร |
|---|---|---|
| คีย์ไป dimension | `order_date_key`, `order_time_key`, `customer_key`, `store_key`, `channel_key`, `drink_category_key` | JOIN กับ dimension เพื่อกรองและจัดกลุ่ม |
| Degenerate dimension | `order_id` | รหัสที่ไม่มีตารางมิติของตัวเอง ใช้นับใบสั่งซื้อ |
| ตัววัด | `total_spend`, `cart_size`, `num_customizations`, `fulfillment_time_min`, `customer_satisfaction` | นำไป SUM, AVG หรือคำนวณ |
| ตัวบ่งชี้ (flag) | `is_rewards_member`, `has_food_item`, `order_ahead` | กรองและเปรียบเทียบกลุ่ม ค่าเปลี่ยนได้ตามใบสั่งซื้อ |
| รายละเอียดอื่น | `insertion_timestamp` | เวลาที่โหลดแถวเข้า warehouse |

## ข้อสังเกตจากข้อมูลต้นทาง (ตรวจแล้ว)

| เรื่อง | ผลที่พบ | ผลต่อการออกแบบ |
|---|---|---|
| แถวซ้ำ | ไม่มี · `order_id` ไม่ซ้ำ 100,000 ค่า | staging ไม่ต้องตัดแถว |
| ค่าว่าง | ไม่มีในทุกคอลัมน์ | ไม่ต้องมีแถว `Unknown` ใน dimension |
| `customer_age_group`, `customer_gender` | ลูกค้า 1 รหัสมีค่าเดียวเสมอ | เก็บใน `dim_customer` ได้ |
| `is_rewards_member` | ลูกค้า 13,873 จาก 14,988 รายมีทั้ง `True` และ `False` | เป็นสถานะตอนสั่งซื้อ จึงเก็บใน fact ไม่เก็บใน `dim_customer` |
| `store_location_type`, `region` | สาขา 1 รหัสมีค่าเดียวเสมอ | เก็บใน `dim_store` ได้ |
| `day_of_week` | ตรงกับ `order_date` ทุกแถว | คำนวณใหม่จาก `order_date` ใน `dim_date` แทนการเก็บซ้ำใน fact |
| `order_ahead` | `True` เฉพาะช่องทาง `Mobile App` | ใช้เป็น flag ใน fact |

## วิธีหาแถวซ้ำ

```sql
SELECT order_id, COUNT(*) AS n
FROM raw.starbucks_orders
GROUP BY order_id
HAVING COUNT(*) > 1
```
