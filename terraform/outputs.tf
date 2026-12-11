output "catalog_name" {
  value = databricks_catalog.product.name
}

output "schemas" {
  value = { for name, schema in databricks_schema.layer : name => schema.id }
}

output "external_location" {
  value = databricks_external_location.lake.name
}
