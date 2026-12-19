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

import jakarta.ws.rs.container.ContainerRequestContext;
import jakarta.ws.rs.container.ContainerRequestFilter;
import jakarta.ws.rs.container.PreMatching;
import jakarta.ws.rs.core.HttpHeaders;

/**
 * The EDC 1.0 control plane sends no {@code Authorization} header to a data plane registered without an authorization
 * profile, while the Dataplane SDK refuses signaling calls without one. For the {@code none} profile of a local stack,
 * this filter supplies {@code Bearer none} when the header is missing. Only active with
 * {@code tx.dataplane.azure.signaling.auth=none}: the signaling API must then be reachable by the control plane only.
 */
@PreMatching
public class NoneAuthorizationRequestFilter implements ContainerRequestFilter {

    static final String NONE_HEADER = "Bearer none";

    @Override
    public void filter(ContainerRequestContext requestContext) {
        if (requestContext.getHeaderString(HttpHeaders.AUTHORIZATION) == null) {
            requestContext.getHeaders().putSingle(HttpHeaders.AUTHORIZATION, NONE_HEADER);
        }
    }
}
