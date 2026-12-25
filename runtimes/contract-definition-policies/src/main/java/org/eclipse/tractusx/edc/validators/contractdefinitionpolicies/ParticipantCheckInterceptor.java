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

package org.eclipse.tractusx.edc.validators.contractdefinitionpolicies;

import jakarta.json.JsonObject;
import jakarta.ws.rs.container.ContainerRequestContext;
import jakarta.ws.rs.container.ContainerRequestFilter;
import jakarta.ws.rs.core.SecurityContext;
import jakarta.ws.rs.ext.ReaderInterceptor;
import jakarta.ws.rs.ext.ReaderInterceptorContext;
import org.eclipse.edc.api.auth.spi.AuthorizationService;
import org.eclipse.edc.participantcontext.spi.types.ParticipantContext;
import org.eclipse.edc.transform.spi.TypeTransformerRegistry;
import org.eclipse.edc.validator.spi.Violation;
import org.eclipse.edc.web.spi.exception.ValidationFailureException;
import org.eclipse.edc.web.spi.validation.SchemaType;

import java.io.IOException;
import java.util.Arrays;
import java.util.List;

/**
 * Runs a check on a request body of the Management API v5, with the participant context of the path. EDC has read,
 * validated and expanded the body by then; the object is transformed the way the controller does it.
 */
class ParticipantCheckInterceptor<T> implements ContainerRequestFilter, ReaderInterceptor {

    private static final String REQUEST = ParticipantCheckInterceptor.class.getName() + ".request";

    private final String type;
    private final Class<T> clazz;
    private final TypeTransformerRegistry transformers;
    private final AuthorizationService authorizationService;
    private final Check<T> check;

    ParticipantCheckInterceptor(String type, Class<T> clazz, TypeTransformerRegistry transformers, AuthorizationService authorizationService, Check<T> check) {
        this.type = type;
        this.clazz = clazz;
        this.transformers = transformers;
        this.authorizationService = authorizationService;
        this.check = check;
    }

    @Override
    public void filter(ContainerRequestContext context) {
        var path = context.getUriInfo().getPathParameters();
        context.setProperty(REQUEST, new Request(path.getFirst("participantContextId"), path.getFirst("id"), context.getSecurityContext()));
    }

    @Override
    public Object aroundReadFrom(ReaderInterceptorContext context) throws IOException {
        var body = context.proceed();
        if (!(body instanceof JsonObject json) || !isChecked(context)) {
            return body;
        }
        var request = (Request) context.getProperty(REQUEST);

        // The controller authorizes the caller after this point and answers with the error. Until then nothing about the
        // stored objects of a participant may leak to a caller without access to it.
        var participant = request.participantContextId();
        if (authorizationService.authorize(request.securityContext(), participant, participant, ParticipantContext.class).failed()) {
            return body;
        }

        // an object that can't be transformed is refused by the controller as well
        var object = transformers.transform(json, clazz);
        if (object.succeeded()) {
            var violations = check.apply(participant, request.id(), object.getContent());
            if (!violations.isEmpty()) {
                throw new ValidationFailureException(violations);
            }
        }
        return body;
    }

    private boolean isChecked(ReaderInterceptorContext context) {
        return Arrays.stream(context.getAnnotations())
                .anyMatch(a -> a instanceof SchemaType schemaType && Arrays.asList(schemaType.value()).contains(type));
    }

    @FunctionalInterface
    interface Check<T> {
        List<Violation> apply(String participantContextId, String pathId, T object);
    }

    private record Request(String participantContextId, String id, SecurityContext securityContext) {
    }
}
