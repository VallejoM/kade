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
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: kade
kade.vallejom.github.io/tenant: {{ include "tenant.name" . }}
{{- end }}
