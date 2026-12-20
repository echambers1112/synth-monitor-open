{{- define "synth.name" -}}
{{- .Release.Name | trunc 40 | trimSuffix "-" -}}
{{- end -}}

{{- define "synth.labels" -}}
app.kubernetes.io/name: synth-monitor
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{- define "synth.cpSelector" -}}
app.kubernetes.io/name: synth-monitor
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: control-plane
{{- end -}}

{{- define "synth.workerSelectorBase" -}}
app.kubernetes.io/name: synth-monitor
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: worker
{{- end -}}

{{- define "synth.cpName" -}}
{{- printf "%s-control-plane" (include "synth.name" .) -}}
{{- end -}}

{{- define "synth.image" -}}
{{- $tag := default .Chart.AppVersion .Values.image.tag -}}
{{- if .Values.image.digest -}}
{{- printf "%s@%s" .Values.image.repository .Values.image.digest -}}
{{- else -}}
{{- printf "%s:%s" .Values.image.repository $tag -}}
{{- end -}}
{{- end -}}

{{- define "synth.host" -}}
{{- if .Values.route.enabled -}}{{ .Values.route.host }}{{- else if .Values.ingress.enabled -}}{{ .Values.ingress.host }}{{- end -}}
{{- end -}}

{{- define "synth.publicUrl" -}}
{{- if .Values.controlPlane.publicUrl -}}
{{ .Values.controlPlane.publicUrl }}
{{- else if (include "synth.host" .) -}}
{{ printf "https://%s" (include "synth.host" .) }}
{{- end -}}
{{- end -}}

{{- define "synth.tlsSecret" -}}
{{- if .Values.tls.serviceCA -}}{{ printf "%s-tls" (include "synth.cpName" .) }}{{- else -}}{{ required "tls.secretName is required when tls.serviceCA is false" .Values.tls.secretName }}{{- end -}}
{{- end -}}

{{- define "synth.caBundleName" -}}
{{- printf "%s-ca" (include "synth.name" .) -}}
{{- end -}}

{{/* The scratch volumes the random UID needs: the image's own folders are not
     writable by it (claim C6). */}}
{{- define "synth.scratchMounts" -}}
- {name: scratch, mountPath: /scratch}
- {name: test-results, mountPath: /app/test-results}
- {name: tmp, mountPath: /tmp}
{{- end -}}
{{- define "synth.scratchVolumes" -}}
- {name: scratch, emptyDir: {}}
- {name: test-results, emptyDir: {}}
- {name: tmp, emptyDir: {}}
{{- end -}}

{{- define "synth.containerSecurity" -}}
allowPrivilegeEscalation: false
capabilities: {drop: [ALL]}
{{- end -}}

{{- define "synth.podSecurity" -}}
runAsNonRoot: true
seccompProfile: {type: RuntimeDefault}
{{- end -}}
