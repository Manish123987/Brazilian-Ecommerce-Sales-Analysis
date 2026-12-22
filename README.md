# Brazilian-Ecommerce-Sales-Analysis
End-to-end Data Analyst project using MySQL, Python, and Power BI on the Olist Brazilian E-Commerce dataset.

## Project overview

Analyze the Olist Brazilian e-commerce dataset using MySQL, Python, and Power BI to understand revenue, order trends, customer retention, delivery performance, and product and seller performance.

## Repository contents

- [SQL analysis](SQL/Olist_Brazilian_Ecommerce_SQL_Analysis.sql) — validation and business analysis queries for the nine cleaned tables.
- [Python analysis](Python/Olist_Brazilian_Ecommerce_Python_Analysis.py) — reconstructed analysis script using pandas, SQLAlchemy, and visualization libraries.
- [Dashboard screenshots](Dashboard_screenshots/) — executive overview and sales & product analysis.

## Key findings

| Metric | Value |
|---|---:|
| Total orders | 99,441 |
| Product revenue | R$13,591,643.70 |
| Total payment value | R$16,008,872.12 |
| Unique customers | 96,096 |
| Repeat purchase rate | 3.12% |
| On-time delivery rate | 93.23% |

## Dashboard previews

### Executive overview

![Executive overview](Dashboard_screenshots/Executive%20Overview.png.png)

### Sales & product analysis

![Sales and product analysis](Dashboard_screenshots/Sales%20%26%20Product%20Analysis.png.png)

## Reproducing the analysis

The scripts assume the cleaned `olist_analytics` MySQL tables already exist. Configure your own database connection and output path locally before running the Python script. Do not commit real credentials.

The scripts reconstruct the original project analysis; the original notebook, raw dataset, CSV exports, and Power BI workbook are not included in this repository upload.
