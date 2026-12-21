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

import org.eclipse.dataplane.domain.Result;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.concurrent.atomic.AtomicInteger;

import static org.assertj.core.api.Assertions.assertThat;

class AzureDataFlowHandlerTest {

    private static final Result<Void> LEASED =
            Result.failure(new IllegalStateException("control-plane responded with 409: TransferProcess x is currently leased!"));

    @Test
    void signal_isSentAgain_whileTheControlPlaneHoldsTheLease() throws InterruptedException {
        var calls = new AtomicInteger();
        var log = new ArrayList<String>();
        var pauses = new ArrayList<Long>();

        AzureDataFlowHandler.signal("f1", "completed", () -> calls.incrementAndGet() < 3 ? LEASED : Result.success(),
                log::add, pauses::add);

        assertThat(calls).hasValue(3);
        assertThat(pauses).containsExactly(250L, 500L);
        assertThat(log).containsExactly("data flow f1: completed delivered at attempt 3");
    }

    @Test
    void signal_isSentOnce_whenItIsAccepted() throws InterruptedException {
        var calls = new AtomicInteger();
        var log = new ArrayList<String>();

        AzureDataFlowHandler.signal("f1", "completed", () -> {
            calls.incrementAndGet();
            return Result.success();
        }, log::add, millis -> { });

        assertThat(calls).hasValue(1);
        assertThat(log).isEmpty();
    }

    @Test
    void signal_givesUp_afterTheRetryTime() throws InterruptedException {
        var waited = new AtomicInteger();
        var log = new ArrayList<String>();

        AzureDataFlowHandler.signal("f1", "errored", () -> LEASED, log::add, millis -> waited.addAndGet((int) millis));

        assertThat((long) waited.get()).isGreaterThanOrEqualTo(AzureDataFlowHandler.SIGNAL_RETRY_MS);
        assertThat(log).singleElement().asString().startsWith("data flow f1: errored not delivered after");
    }
}
