{{/*
Expand the name of the chart.
*/}}
{{- define "common.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
Truncated at 63 chars (DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "common.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "common.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "common.labels" -}}
helm.sh/chart: {{ include "common.chart" . }}
{{ include "common.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "common.selectorLabels" -}}
app.kubernetes.io/name: {{ include "common.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Validate that existingSecret is set — the gateway token is required for authentication.
*/}}
{{- define "openclaw.validateSecret" -}}
{{- if not .Values.existingSecret -}}
  {{- fail "existingSecret must be set — the gateway token is required for authentication" -}}
{{- end -}}
{{- end -}}

{{/*
Probe spec with one handler.

httpGet replaces exec. Argo CD strips explicit nulls before Helm merges
parent values, so `exec: null` does not remove this chart's default exec
and the API rejects a probe that still has both handlers.
*/}}
{{- define "openclaw.probeSpec" -}}
{{- $spec := . -}}
{{- if $spec.httpGet -}}
{{- $spec = omit $spec "exec" -}}
{{- end -}}
{{- toYaml $spec -}}
{{- end -}}

{{/*
Pod security context.

fsGroup: false means no fsGroup, and no fsGroupChangePolicy with it. A
consumer cannot remove the default with null: Helm 4 keeps a subchart
default when the parent sets the key to null.
*/}}
{{- define "openclaw.podSecurityContext" -}}
{{- $ctx := .Values.podSecurityContext -}}
{{- if and (hasKey $ctx "fsGroup") (kindIs "bool" $ctx.fsGroup) (not $ctx.fsGroup) -}}
{{- $ctx = omit $ctx "fsGroup" "fsGroupChangePolicy" -}}
{{- end -}}
{{- toYaml $ctx -}}
{{- end -}}

{{/*
Create the name of the service account to use
*/}}
{{- define "common.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "common.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Shared env for the gateway and the doctor init container.
*/}}
{{- define "openclaw.containerEnv" -}}
- name: HOME
  value: /home/node
- name: OPENCLAW_CONFIG_DIR
  value: /home/node/.openclaw
- name: NODE_ENV
  value: production
- name: NPM_CONFIG_CACHE
  value: /tmp/npm-cache
- name: XDG_CACHE_HOME
  value: /tmp/.cache
- name: UV_CACHE_DIR
  value: /tmp/uv-cache
- name: UV_TOOL_DIR
  value: /tmp/uv-tools
- name: UV_DATA_DIR
  value: /tmp/uv-data
- name: UV_PYTHON_INSTALL_DIR
  value: /tmp/uv-python
{{- range $i, $val := .Values.env }}
{{- if hasKey $val "value" }}
- name: {{ $val.name | quote }}
  value: {{ $val.value | quote }}
{{- else if $val.valueFrom }}
- name: {{ $val.name | quote }}
  valueFrom:
    {{- toYaml $val.valueFrom | nindent 4 }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Writable mounts shared by the gateway and the doctor init container.
*/}}
{{- define "openclaw.containerVolumeMounts" -}}
{{- range $name := .Values.persistence | keys | sortAlpha }}
{{- $pvc := index $.Values.persistence $name }}
{{- if $pvc.enabled }}
- name: {{ $name }}
  mountPath: {{ $pvc.mountPath }}
  readOnly: {{ default false $pvc.readOnly }}
{{- range $extra := $pvc.extraMounts | default list }}
- name: {{ $name }}
  mountPath: {{ $extra.mountPath }}
  {{- with $extra.subPath }}
  subPath: {{ . }}
  {{- end }}
  readOnly: {{ default false $extra.readOnly }}
{{- end }}
{{- end }}
{{- end }}
{{- if .Values.tmpDir.enabled }}
- name: tmp
  mountPath: /tmp
  subPath: gateway-tmp
{{- end }}
{{- end }}

{{/*
True when a start-of-pod doctor --fix should run before the gateway.
Skipped while parked so an operator can snapshot before a migration.
*/}}
{{- define "openclaw.doctorOnStart" -}}
{{- if and .Values.doctor.onStart (not .Values.debug.enabled) -}}
true
{{- end -}}
{{- end }}
