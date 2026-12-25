# Thin Tractus-X control plane image: the unmodified upstream image of EDC 1.0.0 plus extension jars. Built by build.sh.
FROM ghcr.io/eclipse-edc/controlplane:1.0.0

COPY contract-definition-policies.jar /app/extensions/

# as upstream, with the extensions on the class path ("-jar" would ignore it)
ENTRYPOINT ["java", "-javaagent:/app/opentelemetry-javaagent.jar", "-cp", "/app/controlplane.jar:/app/extensions/*", "org.eclipse.edc.boot.system.runtime.BaseRuntime"]
