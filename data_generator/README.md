# Data generator

Do not modify this folder. Generate your data with the seed from your email:

```bash
python data_generator/generate_data.py --seed <YOUR_SEED> --out data/raw
```

Output:

```
data/raw/
├── batch_01/   customers.json, products.csv, orders.csv, order_items.csv  (initial load)
└── batch_02/   customers.json, products.csv, orders.csv, order_items.csv  (incremental load)
```

The same seed always produces the same data. Only the Python standard library is needed.
