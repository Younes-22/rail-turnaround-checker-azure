# The shared space the app runs in, joined to our subnet. Like an ECS cluster.
resource "azurerm_container_app_environment" "main" {
  name                       = "cae-${var.namespace}"
  resource_group_name        = var.resource_group_name
  location                   = var.location
  logs_destination           = "log-analytics"
  log_analytics_workspace_id = var.log_analytics_workspace_id
  infrastructure_subnet_id   = var.subnet_id
  tags                       = var.tags

  # Pay per use, with no servers to size. The newer environment type needs this block.
  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }
}

# The app itself. Like an ECS service.
resource "azurerm_container_app" "main" {
  name                         = "ca-${var.namespace}"
  resource_group_name          = var.resource_group_name
  container_app_environment_id = azurerm_container_app_environment.main.id
  workload_profile_name        = "Consumption"
  revision_mode                = "Single"
  tags                         = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [var.identity_id]
  }

  # Pull images with the identity, so there is no registry password.
  registry {
    server   = var.registry_login_server
    identity = var.identity_id
  }

  # The password comes from Key Vault, read with the app's identity.
  secret {
    name                = "database-password"
    key_vault_secret_id = var.database_password_secret_id
    identity            = var.identity_id
  }

  ingress {
    external_enabled = true
    target_port      = var.target_port
    transport        = "http"

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = var.min_replicas
    max_replicas = var.max_replicas

    container {
      name   = "app"
      image  = var.image
      cpu    = var.cpu
      memory = var.memory

      env {
        name  = "DATABASE_HOST"
        value = var.database_host
      }

      env {
        name  = "DATABASE_NAME"
        value = var.database_name
      }

      env {
        name  = "DATABASE_USER"
        value = var.database_user
      }

      env {
        name        = "DATABASE_PASSWORD"
        secret_name = "database-password"
      }

      # Container Apps ignores the HEALTHCHECK in the Dockerfile, so it needs its own probes.
      liveness_probe {
        transport               = "HTTP"
        path                    = "/health"
        port                    = var.target_port
        initial_delay           = 5
        interval_seconds        = 10
        failure_count_threshold = 3
      }

      readiness_probe {
        transport               = "HTTP"
        path                    = "/health"
        port                    = var.target_port
        initial_delay           = 5
        interval_seconds        = 10
        failure_count_threshold = 3
      }
    }
  }

  # The pipeline deploys new images. Terraform should not undo that.
  lifecycle {
    ignore_changes = [template[0].container[0].image]
  }
}

resource "azurerm_monitor_action_group" "main" {
  name                = "ag-${var.namespace}"
  resource_group_name = var.resource_group_name
  short_name          = "rtc-alerts"
  tags                = var.tags

  email_receiver {
    name          = "owner"
    email_address = var.alert_email
  }
}

resource "azurerm_monitor_metric_alert" "restarts" {
  name                = "alert-${var.namespace}-restarts"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_container_app.main.id]
  description         = "The app container restarted."
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT5M"
  tags                = var.tags

  criteria {
    metric_namespace = "Microsoft.App/containerApps"
    metric_name      = "RestartCount"
    aggregation      = "Total"
    operator         = "GreaterThan"
    threshold        = 0
  }

  action {
    action_group_id = azurerm_monitor_action_group.main.id
  }
}
