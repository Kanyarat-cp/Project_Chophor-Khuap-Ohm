select
    quantity,
    price,
    quantity * price as total_price
from sales

products
where quantity > 10