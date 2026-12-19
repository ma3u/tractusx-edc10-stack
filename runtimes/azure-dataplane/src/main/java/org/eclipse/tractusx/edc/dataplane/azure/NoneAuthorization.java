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
import org.eclipse.dataplane.domain.registration.Authorization;
import org.eclipse.dataplane.domain.registration.AuthorizationProfile;

/**
 * No authentication between the control plane and the data plane ({@code none} authorization profile), for a local
 * stack where both run in one private network. Every caller is the control plane {@link #CALLER}.
 */
public class NoneAuthorization implements Authorization {

    public static final String TYPE = "none";
    public static final String CALLER = "anonymous";

    @Override
    public String type() {
        return TYPE;
    }

    @Override
    public Result<String> authorizationHeader(AuthorizationProfile profile) {
        return Result.success("Bearer none");
    }

    @Override
    public Result<String> extractCallerId(String authorizationHeader) {
        return Result.success(CALLER);
    }
}
