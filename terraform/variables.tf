variable "databricks_host" {
  type        = string
  description = "HTTPS URL of the Azure Databricks workspace."
}

variable "catalog_name" {
  type    = string
  default = "finance_prod"
}

variable "schemas" {
  type     = set(string)
  default  = ["raw", "curated"]
  nullable = false
}

variable "analyst_readable_schemas" {
  type     = set(string)
  default  = ["curated"]
  nullable = false

  validation {
    condition     = length(setsubtract(var.analyst_readable_schemas, var.schemas)) == 0
    error_message = "Every readable schema must also be listed in schemas."
  }
}

variable "groups" {
  type = object({ owners = string, engineers = string, analysts = string })
  default = {
    owners    = "grp-finance-owners"
    engineers = "grp-finance-engineers"
    analysts  = "grp-finance-analysts"
  }
}

variable "access_connector_id" {
  type        = string
  description = "ARM resource ID of the Azure Databricks access connector."
}

variable "adls_url" {
  type        = string
  description = "Dedicated path for this data product."
}
