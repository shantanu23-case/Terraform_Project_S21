import kopf
from kubernetes import client, config
import requests
import os
import subprocess
# Load kubeconfig
config.load_kube_config(context="arn:aws:eks:ap-south-1:242200985357:cluster/self-healing-cluster")
# Kubernetes API client
v1 = client.CoreV1Api()
DISCORD_WEBHOOK = os.getenv("DISCORD_WEBHOOK")
def send_discord_alert(pod_name, namespace):

    if not DISCORD_WEBHOOK:
        print("Discord webhook not configured")
        return

    message = {
        "content": f"""
🚨 CrashLoopBackOff Detected

📦 Pod: {pod_name}
📁 Namespace: {namespace}

✅ Self-healing executed successfully
"""
    }
    try:
        requests.post(
            DISCORD_WEBHOOK,
            json=message
        )
        print("Discord notification sent")
    except Exception as e:
        print(f"Discord error: {e}")
# Kubernetes Pod Event Watcher

@kopf.on.event('', 'v1', 'pods')

def pod_event(event, **kwargs):
    print("EVENT RECEIVED")
    pod = event['object']
    metadata = pod.get("metadata", {})
    status = pod.get("status", {})
    pod_name = metadata.get("name")
    namespace = metadata.get("namespace")
    container_statuses = status.get("containerStatuses", [])
    if not container_statuses:
        return
    for container in container_statuses:
        state = container.get("state", {})
        waiting = state.get("waiting")
        if not waiting:
            continue
        reason = waiting.get("reason")
        print(f"Pod: {pod_name} | Reason: {reason}")
        # Detect CrashLoopBackOff
        if reason == "CrashLoopBackOff":
            print(f"[ALERT] CrashLoopBackOff detected: {pod_name}")
            try:
                subprocess.run([
                    "kubectl",
                    "delete",
                    "pod",
                    pod_name,
                    "-n",
                    namespace
                ])
                print(f"[HEALED] Deleted pod: {pod_name}")
                # Send Discord alert
                send_discord_alert(
                    pod_name,
                    namespace
                )
            except Exception as e:
                print(f"Healing error: {e}")