{{/* Labels of every object; the selectors keep only `app` (immutable once created) */}}
{{- define "osm.labels" -}}
app.kubernetes.io/part-of: osm
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
{{- end }}

{{/* Pods run on the workers only */}}
{{- define "osm.workers" -}}
affinity:
  nodeAffinity:
    requiredDuringSchedulingIgnoredDuringExecution:
      nodeSelectorTerms:
        - matchExpressions:
            - key: node-role.kubernetes.io/control-plane
              operator: DoesNotExist
{{- end }}

{{/* Image of an osm application: osm.image (dict "root" . "name" "osm-fetcher") */}}
{{- define "osm.image" -}}
{{- required "image.registry is required" .root.Values.image.registry }}/{{ .name }}:{{ .root.Values.image.tag | default .root.Chart.AppVersion }}
{{- end }}

{{- define "osm.imagePullSecrets" -}}
{{- with .Values.imagePullSecrets }}
imagePullSecrets:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- end }}
