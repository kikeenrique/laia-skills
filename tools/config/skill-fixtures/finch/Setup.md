# First Finch import

Install the Finch CLI and save a CSV file with the columns `id` and `email` as `contacts.csv`.

Validate the file before adding any rows to the local queue.

```text
finch import contacts.csv --preview --strict
```

Resolve any validation errors before proceeding.
