use crate::model::FormattedPressureAlert;
use anyhow::Result;
use reqwest::Client;
use serde_json::json;

pub struct LokiExporter {
    client: Client,
    endpoint: String,
}

impl LokiExporter {
    pub fn new(loki_url: &str) -> Self {
        let endpoint = format!("{}/loki/api/v1/push", loki_url.trim_end_matches('/'));
        Self {
            client: Client::new(),
            endpoint,
        }
    }

    pub async fn push_alert(&self, alert: &FormattedPressureAlert) -> Result<()> {
        let now_ns = chrono::Utc::now().timestamp_nanos_opt().unwrap_or(0);
        let log_line = serde_json::to_string(alert)?;

        let payload = json!({
            "streams": [
                {
                    "stream": {
                        "job": "ebpf-oom-shield",
                        "service": alert.service_name.clone(),
                        "pressure_level": alert.pressure_level.clone(),
                        "cgroup": format!("{:#x}", alert.cgroup_id),
                        "oom_prevented": alert.oom_kill_prevented.to_string(),
                    },
                    "values": [
                        [now_ns.to_string(), log_line]
                    ]
                }
            ]
        });

        self.client
            .post(&self.endpoint)
            .json(&payload)
            .send()
            .await?;

        Ok(())
    }
}
