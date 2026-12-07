{{- define "iss.labels" -}}
{{ toJson .Values.labels }}
{{- end -}}

{{- define "iss.podLabels" -}}
{{ toJson (merge (dict "app.kubernetes.io/name" .name) .root.Values.labels) }}
{{- end -}}

{{- define "iss.workloads" -}}
{{ toJson (concat (list "history" "fetcher" "ui") (ternary (list) (list "certbot" "cloudflared") .Values.public)) }}
{{- end -}}

{{- define "iss.wifVolumes" -}}
- name: gcp-token
  projected:
    sources:
      - serviceAccountToken: {{ toJson (dict "audience" .root.Values.wifAudience "expirationSeconds" 3600 "path" "token") }}
- name: gcp-wif
  configMap: {name: gcp-wif-{{ .name }}}
{{- end -}}

{{- define "iss.wifMountsWith" -}}
{{ toJson (append .root.Values.wifMounts .extra) }}
{{- end -}}

{{- define "iss.proxy" -}}
- name: cloudsql-proxy
  image: {{ .Values.mirrored.cloudsql_proxy }}
  restartPolicy: Always
  args: {{ toJson (list "--private-ip" "--auto-iam-authn" "--address" "127.0.0.1" "--port" (toString .Values.app.POSTGRES_PORT) .Values.cloudsqlInstance) }}
  env: {{ toJson .Values.wifEnv }}
  securityContext: {{ toJson .Values.containerSecurity }}
  resources: {{ toJson .Values.resources.small }}
  volumeMounts: {{ toJson .Values.wifMounts }}
{{- end -}}

{{- define "iss.iamUser" -}}
{{ printf "%s-wl-%s@%s.iam" .root.Values.prefix .name .root.Values.projectId }}
{{- end -}}
