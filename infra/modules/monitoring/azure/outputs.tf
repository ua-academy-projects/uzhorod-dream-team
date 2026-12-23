output "dashboard_url" {
  value = "https://portal.azure.com/#@/resource${azurerm_application_insights_workbook.cluster.id}/workbook"
}
