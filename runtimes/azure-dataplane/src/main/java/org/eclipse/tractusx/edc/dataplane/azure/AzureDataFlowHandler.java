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

import jakarta.ws.rs.BadRequestException;
import org.eclipse.dataplane.Dataplane;
import org.eclipse.dataplane.domain.DataAddress;
import org.eclipse.dataplane.domain.Result;
import org.eclipse.dataplane.domain.dataflow.DataFlow;
import org.eclipse.dataplane.exception.ResourceNotFoundException;

import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.function.Consumer;
import java.util.function.Supplier;

/**
 * The Data Plane Signaling logic of the Azure data plane, for the transfer types {@code AzureStorage-PUSH},
 * {@code AzureStorage-PULL}, {@code AzureDataLake-PUSH} and {@code AzureDataLake-PULL}.
 * <ul>
 *     <li>provider, pull: on start, a read-only SAS of the dataset goes to the consumer in the DataAddress</li>
 *     <li>provider, push: on start, the dataset is copied to the destination the consumer prepared, then the data
 *     flow is completed (or errored)</li>
 *     <li>consumer, push: on prepare, the destination with a write-only SAS; the destination comes from the transfer
 *     request's data plane metadata ({@code endpoint}, or {@code container} and {@code path} in the default account)
 *     or is a folder named after the data flow in the default destination</li>
 *     <li>consumer, pull: on started, when the consumer has a destination, the data is copied there and the data flow
 *     completed; otherwise the consumer's application uses the SAS itself</li>
 * </ul>
 */
public class AzureDataFlowHandler {

    public static final String EDC_NAMESPACE = "https://w3id.org/edc/v0.0.1/ns/";
    static final long SIGNAL_RETRY_MS = 30_000;

    private final DatasetRegistry datasets;
    private final AzureStorageService storage;
    private final AzureLocation defaultDestination;
    private final ExecutorService executor;
    private final Consumer<String> log;
    private final Map<String, AtomicBoolean> running = new ConcurrentHashMap<>();
    private Supplier<Dataplane> dataplane;

    /**
     * @param defaultDestination where a consumer receives data when the transfer request names no destination; may be null
     */
    public AzureDataFlowHandler(DatasetRegistry datasets, AzureStorageService storage, AzureLocation defaultDestination,
                                ExecutorService executor, Consumer<String> log) {
        this.datasets = datasets;
        this.storage = storage;
        this.defaultDestination = defaultDestination;
        this.executor = executor;
        this.log = log;
    }

    public void dataplane(Supplier<Dataplane> dataplane) {
        this.dataplane = dataplane;
    }

    public static String endpointType(DataFlow flow) {
        var profile = flow.getProfile();
        var index = profile == null ? -1 : profile.lastIndexOf('-');
        if (index < 0) {
            throw new IllegalArgumentException("no transfer type on data flow " + flow.getId());
        }
        return profile.substring(0, index);
    }

    public Result<DataFlow> prepare(DataFlow flow) {
        if (!flow.isPush()) {
            return Result.success(flow);
        }
        return attempt(() -> {
            var destination = destination(flow)
                    .orElseThrow(() -> new IllegalArgumentException("a push transfer needs a destination: data plane metadata "
                            + "'endpoint', or 'container'/'path' with a default destination configured"));
            if (destination.sasToken() == null) {
                destination = storage.writeAccess(destination);
            }
            flow.setDataAddress(destination.withEndpointType(endpointType(flow)).toDataAddress(true));
            log.accept("prepared " + flow.getId() + ": destination " + destination);
            return flow;
        });
    }

    public Result<DataFlow> start(DataFlow flow) {
        return attempt(() -> {
            var source = datasets.get(flow.getDatasetId())
                    .orElseThrow(() -> new ResourceNotFoundException("unknown dataset " + flow.getDatasetId()));
            var file = storage.isFile(source);
            if (flow.isPull()) {
                var access = storage.readAccess(source, file).withEndpointType(endpointType(flow));
                flow.setDataAddress(access.toDataAddress(!file));
                log.accept("started pull " + flow.getId() + ": " + access.withSasToken(null));
                return flow;
            }
            var destinationAddress = flow.getDataAddress();
            var destination = AzureLocation.of(destinationAddress);
            var folder = !"file".equals(property(destinationAddress, AzureLocation.PATH_TYPE));
            copyAsync(flow.getId(), source, destination, folder, true);
            return flow;
        });
    }

    public Result<DataFlow> started(DataFlow flow) {
        if (!flow.isPull()) {
            return Result.success(flow);
        }
        return attempt(() -> {
            var destination = destination(flow);
            if (destination.isEmpty()) {
                log.accept("started pull " + flow.getId() + ": no destination, the consumer uses the SAS itself");
                return flow;
            }
            var source = AzureLocation.of(flow.getDataAddress());
            var target = destination.get();
            if (target.sasToken() == null) {
                target = storage.writeAccess(target); // creates the container if needed
            }
            // the destination is a folder: a file keeps its name, a folder its blob names
            copyAsync(flow.getId(), source, target, true, true);
            return flow;
        });
    }

    public Result<DataFlow> resume(DataFlow flow) {
        return flow.getType() == DataFlow.Type.PROVIDER ? start(flow) : Result.success(flow);
    }

    public Result<DataFlow> stop(DataFlow flow) {
        Optional.ofNullable(running.remove(flow.getId())).ifPresent(cancelled -> cancelled.set(true));
        return Result.success(flow);
    }

    public Result<DataFlow> completed(DataFlow flow) {
        running.remove(flow.getId());
        return Result.success(flow);
    }

    /**
     * Copies in the background once the data flow is stored (the SDK stores it after the callback returns), then
     * reports completed or errored to the control plane.
     */
    private void copyAsync(String flowId, AzureLocation source, AzureLocation destination, boolean folder, boolean complete) {
        var cancelled = new AtomicBoolean();
        running.put(flowId, cancelled);
        executor.submit(() -> {
            Exception failure = null;
            try {
                awaitStored(flowId);
                var written = storage.copy(source, destination, folder, cancelled::get);
                log.accept("data flow " + flowId + ": " + written.size() + " blob(s) to " + destination.withSasToken(null));
            } catch (Exception e) {
                failure = e;
                log.accept("data flow " + flowId + " failed: " + e.getMessage());
            }
            try {
                if (!cancelled.get()) {
                    var error = failure;
                    if (error != null) {
                        signal(flowId, "errored", () -> dataplane.get().notifyErrored(flowId, error), log, Thread::sleep);
                    } else if (complete) {
                        signal(flowId, "completed", () -> dataplane.get().notifyCompleted(flowId), log, Thread::sleep);
                    }
                }
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            } finally {
                running.remove(flowId);
            }
        });
    }

    /**
     * Sends a signal to the control plane. While the control plane still processes the start of the same transfer it
     * answers 409 ("TransferProcess ... is currently leased"), and a small copy can finish before that. So a failed
     * signal is sent again, with a growing pause, for up to {@link #SIGNAL_RETRY_MS}.
     */
    static void signal(String flowId, String what, Supplier<Result<Void>> send, Consumer<String> log, Sleeper sleeper)
            throws InterruptedException {
        var waited = 0L;
        for (var attempt = 1; ; attempt++) {
            var result = send.get();
            if (result.succeeded()) {
                if (attempt > 1) {
                    log.accept("data flow " + flowId + ": " + what + " delivered at attempt " + attempt);
                }
                return;
            }
            if (waited >= SIGNAL_RETRY_MS) {
                log.accept("data flow " + flowId + ": " + what + " not delivered after " + attempt + " attempts: "
                        + result.getException().getMessage());
                return;
            }
            var pause = Math.min(250L * attempt, 2000L);
            sleeper.sleep(pause);
            waited += pause;
        }
    }

    @FunctionalInterface
    interface Sleeper {
        void sleep(long millis) throws InterruptedException;
    }

    private void awaitStored(String flowId) throws InterruptedException {
        for (var i = 0; i < 100; i++) {
            if (dataplane.get().getById(flowId).succeeded()) {
                return;
            }
            Thread.sleep(100);
        }
        throw new IllegalStateException("data flow " + flowId + " was not stored");
    }

    /**
     * Like {@link Result#attempt}, but a request the data plane can't serve (bad input) fails with 400, which the
     * control plane does not retry; an unknown dataset fails with 404 ({@link ResourceNotFoundException}).
     */
    private static Result<DataFlow> attempt(Result.ExceptionThrowingSupplier<DataFlow> supplier) {
        try {
            return Result.success(supplier.get());
        } catch (IllegalArgumentException e) {
            return Result.failure(new BadRequestException(e.getMessage(), e));
        } catch (Exception e) {
            return Result.failure(e);
        }
    }

    private Optional<AzureLocation> destination(DataFlow flow) {
        var metadata = flow.getMetadata() == null ? Map.<String, Object>of() : flow.getMetadata();
        var endpoint = metadata(metadata, "endpoint");
        if (endpoint != null && endpoint.isBlank()) {
            // explicitly no destination: a pull leaves the read SAS to the consumer (EDR)
            return Optional.empty();
        }
        if (endpoint != null) {
            var type = Optional.ofNullable(metadata(metadata, "endpointType")).orElse(endpointType(flow));
            return Optional.of(AzureLocation.parse(type, endpoint, metadata(metadata, AzureLocation.AUTHORIZATION)));
        }
        if (defaultDestination == null) {
            return Optional.empty();
        }
        var container = metadata(metadata, "container");
        var path = metadata(metadata, "path");
        var location = container == null ? defaultDestination
                : new AzureLocation(defaultDestination.endpointType(), defaultDestination.blobServiceUrl(),
                defaultDestination.account(), container, "", null);
        return Optional.of(location.withPath(path != null ? path
                : AzureStorageService.join(location.path(), flow.getId())));
    }

    private static String metadata(Map<String, Object> metadata, String key) {
        var value = Optional.ofNullable(metadata.get(key)).orElse(metadata.get(EDC_NAMESPACE + key));
        return value == null ? null : value.toString();
    }

    private static String property(DataAddress address, String name) {
        if (address == null || address.endpointProperties() == null) {
            return null;
        }
        return address.endpointProperties().stream()
                .filter(p -> name.equals(p.name())).map(DataAddress.EndpointProperty::value).findFirst().orElse(null);
    }
}
