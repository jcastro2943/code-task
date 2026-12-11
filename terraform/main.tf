terraform {
  required_version = ">= 1.9.0"

  required_providers {
    databricks = {
      source  = "databricks/databricks"
      version = "1.95.0"
    }
  }
}

provider "databricks" {
  host = var.databricks_host
}

data "databricks_group" "role" {
  for_each     = var.groups
  display_name = each.value
}

resource "databricks_storage_credential" "lake" {
  name  = "${var.catalog_name}_credential"
  owner = data.databricks_group.role["owners"].display_name
  azure_managed_identity {
    access_connector_id = var.access_connector_id
  }
}

resource "databricks_external_location" "lake" {
  name            = "${var.catalog_name}_location"
  owner           = data.databricks_group.role["owners"].display_name
  url             = trimsuffix(var.adls_url, "/")
  credential_name = databricks_storage_credential.lake.name
}

resource "databricks_catalog" "product" {
  name         = var.catalog_name
  owner        = data.databricks_group.role["owners"].display_name
  storage_root = "${databricks_external_location.lake.url}/managed"
}

resource "databricks_schema" "layer" {
  for_each     = var.schemas
  catalog_name = databricks_catalog.product.name
  name         = each.key
  owner        = data.databricks_group.role["owners"].display_name
}

resource "databricks_grants" "catalog" {
  catalog = databricks_catalog.product.name
  grant {
    principal  = data.databricks_group.role["owners"].display_name
    privileges = ["USE_CATALOG", "MANAGE"]
  }
  dynamic "grant" {
    for_each = toset(["engineers", "analysts"])
    content {
      principal  = data.databricks_group.role[grant.value].display_name
      privileges = ["USE_CATALOG"]
    }
  }
}

resource "databricks_grants" "schema" {
  for_each = databricks_schema.layer
  schema   = each.value.id
  grant {
    principal  = data.databricks_group.role["owners"].display_name
    privileges = ["USE_SCHEMA", "MANAGE"]
  }
  grant {
    principal  = data.databricks_group.role["engineers"].display_name
    privileges = ["USE_SCHEMA", "SELECT", "MODIFY", "CREATE_TABLE"]
  }
  dynamic "grant" {
    for_each = contains(var.analyst_readable_schemas, each.key) ? ["analysts"] : []
    content {
      principal  = data.databricks_group.role[grant.value].display_name
      privileges = ["USE_SCHEMA", "SELECT"]
    }
  }
}
