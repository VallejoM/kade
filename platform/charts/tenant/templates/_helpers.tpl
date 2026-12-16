{{- define "tenant.name" -}}
{{- if ne (.Values.kind | default "") "Tenant" }}
{{- fail "values must include a tenant file from tenants/ (kind: Tenant)" }}
{{- end }}
{{- .Values.metadata.name }}
{{- end }}

{{- define "tenant.namespace" -}}
tenant-{{ include "tenant.name" . }}
{{- end }}

{{- define "tenant.labels" -}}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: kade
kade/tenant: {{ include "tenant.name" . }}
{{- end }}
