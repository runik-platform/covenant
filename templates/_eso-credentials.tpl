{{/* SPDX-License-Identifier: AGPL-3.0-only */}}

{{- define "covenant.meta.esoCredential" -}}
{{- $root := index . 0 -}}
{{- $intent := index . 1 -}}
{{- $providers := index . 2 -}}
{{- $spec := $intent.spec -}}
{{- $store := get $providers $intent.providerRef -}}
{{- $selector := dict "name" $store.name -}}
{{- $pushAnnotations := include "covenant.intentAnnotations" $intent | fromJson -}}
{{- $readWave := toString (add1 $intent.syncWave) -}}
{{- $readAnnotations := include "covenant.intentAnnotations" (list $intent $readWave) | fromJson -}}
{{- $write := list (dict "match" (dict "secretKey" "password" "remoteRef" (dict "remoteKey" $spec.remoteKey "property" $spec.key))) -}}
{{- $push := dict "name" $spec.name "namespace" $spec.namespace "selector" $selector "data" $write "updatePolicy" "IfNotExists" "deletionPolicy" "None" "annotations" $pushAnnotations -}}
{{ include "external-secrets.push-secret" (list $root $push) }}
{{- $read := list (dict "extract" (dict "key" $spec.remoteKey)) -}}
{{- $data := dict $spec.key (printf "{{ .%s }}" $spec.key) -}}
{{- if hasKey $spec "clientId" -}}
  {{- $_ := set $data "client_id" (printf "{{ print %q }}" $spec.clientId) -}}
{{- end -}}
{{- $template := dict "type" "Opaque" "data" $data "metadata" (dict "labels" $spec.labels "annotations" $readAnnotations) -}}
{{- $source := list (dict "secretKey" $spec.key "remoteRef" (dict "key" $spec.remoteKey)) -}}
{{- $external := dict "name" $spec.name "namespace" $spec.namespace "selector" $selector "data" $source "deletionPolicy" "Retain" "labels" $spec.labels "annotations" $readAnnotations "template" $template -}}
{{ include "external-secrets.external-secret" (list $root $external) }}
{{- range $sink := default list $spec.sinks -}}
  {{- $secret := $sink.secret -}}
  {{- $labels := mergeOverwrite (deepCopy $spec.labels) (default dict $secret.labels) -}}
  {{- $annotations := mergeOverwrite (deepCopy (default dict $secret.annotations)) $readAnnotations -}}
  {{- $type := default "Opaque" $secret.type -}}
  {{- $data := include "covenant.esoSinkTemplate" (list $secret $spec.clientId) | fromJson -}}
  {{- $metadata := dict "labels" $labels "annotations" $annotations -}}
  {{- if $data -}}
    {{- $template := dict "type" $type "data" $data "metadata" $metadata -}}
    {{- $external := dict "name" $secret.name "namespace" $sink.namespace "selector" $selector "dataFrom" $read "deletionPolicy" "Retain" "labels" $labels "annotations" $annotations "template" $template -}}
{{ include "external-secrets.external-secret" (list $root $external) }}
  {{- else -}}
    {{- /* ESO copies remote data verbatim when its template has no data entries. */ -}}
    {{- $_ := set $metadata "name" $secret.name -}}
    {{- $_ := set $metadata "namespace" $sink.namespace -}}
    {{- $empty := dict "apiVersion" "v1" "kind" "Secret" "metadata" $metadata "type" $type -}}
{{ printf "\n---\n" }}{{ toYaml $empty }}
  {{- end -}}
{{- end -}}
{{- end -}}

{{- define "covenant.esoSinkTemplate" -}}
{{- $secret := index . 0 -}}
{{- $clientId := index . 1 -}}
{{- $format := default "plain" $secret.format -}}
{{- $data := dict -}}
{{- if has $format (list "plain" "env") -}}
  {{- $output := dict -}}
  {{- include "covenant.clientSinkOutput" (list $secret $clientId $output) -}}
  {{- range $key := $output.keys -}}
    {{- $targetKey := ternary (upper $key | replace "-" "_") $key (eq $format "env") -}}
    {{- $_ := set $data $targetKey (printf "{{ index . %q }}" $key) -}}
  {{- end -}}
  {{- range $key, $value := $output.staticData -}}
    {{- $targetKey := ternary (upper $key | replace "-" "_") $key (eq $format "env") -}}
    {{- $_ := set $data $targetKey (printf "{{ print %q }}" (toString $value)) -}}
  {{- end -}}
  {{- range $key, $value := $secret.templateData -}}
    {{- $_ := set $data $key (printf "{{ $ := dict %q . }}{{ with $ }}%s{{ end }}" "secret" $value) -}}
  {{- end -}}
{{- else if eq $format "json" -}}
  {{- $_ := set $data $secret.name "{{ toJson . }}" -}}
{{- else if eq $format "yaml" -}}
  {{- $_ := set $data $secret.name "{{ toYaml . }}" -}}
{{- else if eq $format "b64" -}}
  {{- $_ := set $data $secret.name "{{ .b64 }}" -}}
{{- else -}}
  {{- fail (printf "covenant: credential sink Secret %q has unsupported format %q" $secret.name $format) -}}
{{- end -}}
{{- $data | toJson -}}
{{- end -}}
