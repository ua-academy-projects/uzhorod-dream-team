{{- define "kyiv-air.labels" -}}
app.kubernetes.io/name: {{ . }}
app.kubernetes.io/part-of: kyiv-air
{{- end }}

{{- define "kyiv-air.podSecurity" -}}
runAsNonRoot: true
seccompProfile:
  type: RuntimeDefault
{{- end }}

{{- define "kyiv-air.containerSecurity" -}}
allowPrivilegeEscalation: false
readOnlyRootFilesystem: true
capabilities:
  drop: [ALL]
{{- end }}

{{- define "kyiv-air.image" -}}
{{ required "image.repository is required" .root.Values.image.repository }}/{{ .name }}:{{ required "image.tag is required" .root.Values.image.tag }}
{{- end }}

{{- define "kyiv-air.databaseURL" -}}
postgres://{{ .user }}:$({{ .passwordVar }})@{{ required "database.host is required" .root.Values.database.host }}:5432/{{ required "database.name is required" .root.Values.database.name }}?sslmode=verify-full&sslrootcert=/etc/kyiv-air/cloudsql/ca.pem
{{- end }}


{{- define "kyiv-air.configEnv" -}}
{{- range $name, $value := .service.env | default dict }}
{{- if not (has $name $.fixed) }}
- name: {{ $name }}
  value: {{ $value | quote }}
{{- end }}
{{- end }}
{{- end }}
