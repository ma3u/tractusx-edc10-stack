/*
 * Copyright (c) 2026 Sopra Steria SE - https://www.soprasteria.de/
 * Copyright (c) 2026 Contributors to the Eclipse Foundation
 * Author: Matthias Buchhorn-Roth <matthias.buchhorn@sopra.com>
 *
 * See the NOTICE file(s) distributed with this work for additional
 * information regarding copyright ownership.
 *
 * This program and the accompanying materials are made available under the
 * terms of the Apache License, Version 2.0 which is available at
 * https://www.apache.org/licenses/LICENSE-2.0.
 *
 * SPDX-License-Identifier: Apache-2.0
 */

package org.eclipse.tractusx.edc.dataplane.azure;

import org.eclipse.dataplane.Dataplane;
import org.eclipse.dataplane.domain.registration.AuthorizationProfile;
import org.eclipse.dataplane.domain.registration.ControlPlaneRegistrationMessage;
import org.eclipse.dataplane.port.DataPlaneRegistrationApiController;
import org.eclipse.dataplane.port.DataPlaneSignalingApiController;
import org.eclipse.edc.runtime.metamodel.annotation.Configuration;
import org.eclipse.edc.runtime.metamodel.annotation.Extension;
import org.eclipse.edc.runtime.metamodel.annotation.Inject;
import org.eclipse.edc.runtime.metamodel.annotation.Setting;
import org.eclipse.edc.runtime.metamodel.annotation.Settings;
import org.eclipse.edc.spi.monitor.Monitor;
import org.eclipse.edc.spi.security.Vault;
import org.eclipse.edc.spi.system.Hostname;
import org.eclipse.edc.spi.system.ServiceExtension;
import org.eclipse.edc.spi.system.ServiceExtensionContext;
import org.eclipse.edc.web.spi.WebService;
import org.eclipse.edc.web.spi.configuration.ApiContext;
import org.eclipse.edc.web.spi.configuration.PortMapping;
import org.eclipse.edc.web.spi.configuration.PortMappingRegistry;
import tools.jackson.core.type.TypeReference;
import tools.jackson.databind.json.JsonMapper;

import java.io.File;
import java.net.URI;
import java.time.Clock;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * The Azure Blob Storage / ADLS Gen2 data plane: Data Plane Signaling through the Eclipse Dataplane Core SDK on an EDC
 * boot runtime (signaling API on the {@code signaling} context, dataset API on the {@code datasets} context).
 */
@Extension(AzureDataPlaneExtension.NAME)
public class AzureDataPlaneExtension implements ServiceExtension {

    public static final String NAME = "Azure Storage Data Plane";
    public static final String DATASETS_CONTEXT = "datasets";
    public static final List<String> PROFILES = List.of("AzureStorage-PUSH", "AzureStorage-PULL",
            "AzureDataLake-PUSH", "AzureDataLake-PULL");

    @Setting(key = "tx.dataplane.azure.id", description = "Id of this data plane", defaultValue = "azure-dataplane")
    private String dataplaneId;

    @Setting(key = "tx.dataplane.azure.controlplane.url", required = false,
            description = "Signaling API of the control plane this data plane reports to, e.g. http://provider:8085/api/signaling")
    private String controlPlaneUrl;

    @Setting(key = "tx.dataplane.azure.datasets.api.key", required = false,
            description = "API key of the dataset API; without it the API is not exposed")
    private String datasetApiKey;

    @Setting(key = "tx.dataplane.azure.datasets.file", required = false,
            description = "JSON file with the datasets to serve: {\"<id>\": {\"endpointType\": ..., \"endpoint\": ...}}")
    private String datasetsFile;

    @Setting(key = "tx.dataplane.azure.destination.endpoint", required = false,
            description = "Default destination of a consumer (container URL and folder), e.g. https://<account>.blob.core.windows.net/incoming")
    private String destinationEndpoint;

    @Setting(key = "tx.dataplane.azure.destination.endpointType", defaultValue = AzureLocation.AZURE_STORAGE,
            description = "Endpoint type of the default destination: AzureStorage or AzureDataLake")
    private String destinationEndpointType;

    @Setting(key = "tx.dataplane.azure.account.key.alias", defaultValue = "%s-key1",
            description = "Vault alias of an account key; %s is the storage account. No key: Microsoft Entra ID (DefaultAzureCredential)")
    private String accountKeyAlias;

    @Setting(key = "tx.dataplane.azure.sas.validity", defaultValue = "PT1H",
            description = "Validity of the SAS tokens handed out (ISO-8601 duration)")
    private String sasValidity;

    @Setting(key = "tx.dataplane.azure.threads", defaultValue = "4", description = "Parallel transfers")
    private int threads;
    @Setting(key = "tx.dataplane.azure.signaling.auth", required = false,
            description = "'none': accept signaling calls without an Authorization header (local stacks only; the EDC 1.0 control plane sends none for a data plane registered without an authorization profile)")
    private String signalingAuth;

    @Configuration
    private SignalingApiConfig signalingApiConfig;

    @Configuration
    private DatasetsApiConfig datasetsApiConfig;

    @Inject
    private WebService webService;
    @Inject
    private PortMappingRegistry portMappingRegistry;
    @Inject
    private Hostname hostname;
    @Inject
    private Vault vault;
    @Inject
    private Monitor monitor;

    private ExecutorService executor;
    private Dataplane dataplane;

    @Override
    public String name() {
        return NAME;
    }

    @Override
    public void initialize(ServiceExtensionContext context) {
        var log = monitor.withPrefix("Azure");
        var clients = new AzureStorageClients(account -> Optional.ofNullable(vault.resolveSecret(accountKeyAlias.formatted(account))));
        var storage = new AzureStorageService(clients, Duration.parse(sasValidity), Clock.systemUTC());
        var datasets = new DatasetRegistry();
        loadDatasets(datasets, log);
        var destination = destinationEndpoint == null ? null : AzureLocation.parse(destinationEndpointType, destinationEndpoint, null);

        executor = Executors.newFixedThreadPool(threads);
        var handler = new AzureDataFlowHandler(datasets, storage, destination, executor, log::info);

        var builder = Dataplane.newInstance()
                .id(dataplaneId)
                .endpoint(signalingApiConfig.dataFlowEndpoint(hostname.get()))
                .registerAuthorization(new NoneAuthorization())
                .authorizationProfile(new AuthorizationProfile(NoneAuthorization.TYPE))
                .onPrepare(flow -> handler.prepare(flow).onFailure(e -> log.warning("prepare " + flow.getId() + " failed: " + e.getMessage(), e)))
                .onStart(flow -> handler.start(flow).onFailure(e -> log.warning("start " + flow.getId() + " failed: " + e.getMessage(), e)))
                .onStarted(flow -> handler.started(flow).onFailure(e -> log.warning("started " + flow.getId() + " failed: " + e.getMessage(), e)))
                .onSuspend(handler::stop)
                .onResume(flow -> handler.resume(flow).onFailure(e -> log.warning("resume " + flow.getId() + " failed: " + e.getMessage(), e)))
                .onTerminate(handler::stop)
                .onCompleted(handler::completed);
        PROFILES.forEach(builder::profile);
        dataplane = builder.build();
        handler.dataplane(() -> dataplane);

        if (controlPlaneUrl != null) {
            dataplane.registerControlPlane(new ControlPlaneRegistrationMessage(NoneAuthorization.CALLER,
                            URI.create(controlPlaneUrl), new AuthorizationProfile(NoneAuthorization.TYPE)))
                    .onFailure(e -> log.severe("control plane not registered: " + e.getMessage()));
        }

        portMappingRegistry.register(new PortMapping(ApiContext.SIGNALING, signalingApiConfig.port(), signalingApiConfig.path()));
        if (NoneAuthorization.TYPE.equals(signalingAuth)) {
            monitor.warning("[Azure] signaling calls without an Authorization header are accepted (tx.dataplane.azure.signaling.auth=none): "
                    + "the signaling API must only be reachable by the control plane");
            webService.registerResource(ApiContext.SIGNALING, new NoneAuthorizationRequestFilter());
        }
        webService.registerResource(ApiContext.SIGNALING, new DataPlaneSignalingApiController(dataplane));
        webService.registerResource(ApiContext.SIGNALING, new DataPlaneRegistrationApiController(dataplane));

        if (datasetApiKey != null) {
            portMappingRegistry.register(new PortMapping(DATASETS_CONTEXT, datasetsApiConfig.port(), datasetsApiConfig.path()));
            webService.registerResource(DATASETS_CONTEXT, new DatasetApiController(datasets, datasetApiKey));
        }
        log.info("profiles %s, %d dataset(s), default destination %s".formatted(PROFILES, datasets.all().size(), destination));
    }

    @Override
    public void shutdown() {
        if (executor != null) {
            executor.shutdownNow();
        }
    }

    private void loadDatasets(DatasetRegistry datasets, Monitor log) {
        if (datasetsFile == null) {
            return;
        }
        Map<String, DatasetApiController.DatasetEntry> entries = JsonMapper.builder().build()
                .readValue(new File(datasetsFile), new TypeReference<>() { });
        entries.forEach((id, entry) -> datasets.put(id, AzureLocation.parse(
                Optional.ofNullable(entry.endpointType()).orElse(AzureLocation.AZURE_STORAGE), entry.endpoint(), null)));
        log.info("loaded %d dataset(s) from %s".formatted(entries.size(), datasetsFile));
    }

    @Settings
    public record SignalingApiConfig(
            @Setting(key = "web.http." + ApiContext.SIGNALING + ".path", defaultValue = "/api/signaling") String path,
            @Setting(key = "web.http." + ApiContext.SIGNALING + ".port", defaultValue = "8083") int port
    ) {
        URI dataFlowEndpoint(String hostname) {
            return URI.create("http://%s:%d%s/v1/dataflows".formatted(hostname, port, path));
        }
    }

    @Settings
    public record DatasetsApiConfig(
            @Setting(key = "web.http." + DATASETS_CONTEXT + ".path", defaultValue = "/admin") String path,
            @Setting(key = "web.http." + DATASETS_CONTEXT + ".port", defaultValue = "8084") int port
    ) {
    }
}
