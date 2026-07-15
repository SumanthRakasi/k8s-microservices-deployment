CREATE TABLE IF NOT EXISTS items (
  id SERIAL PRIMARY KEY,
  name TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO items (name)
SELECT name FROM (VALUES ('Provision EKS with Terraform'), ('Deploy with Helm'), ('Watch it in Grafana')) AS seed(name)
WHERE NOT EXISTS (SELECT 1 FROM items);
