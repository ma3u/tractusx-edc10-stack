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
import jakarta.ws.rs.ext.ReaderInterceptorContext;
import jakarta.ws.rs.container.ContainerRequestContext;
import jakarta.ws.rs.core.MultivaluedHashMap;
import jakarta.ws.rs.core.UriInfo;
import org.eclipse.edc.api.auth.spi.AuthorizationService;
import org.eclipse.edc.spi.result.Result;
import org.eclipse.edc.spi.result.ServiceResult;
import org.eclipse.edc.transform.spi.TypeTransformerRegistry;
import org.eclipse.edc.web.spi.exception.ValidationFailureException;
import org.eclipse.edc.web.spi.validation.SchemaType;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.lang.annotation.Annotation;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.eclipse.edc.validator.spi.Violation.violation;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

class ParticipantCheckInterceptorTest {

    private final AuthorizationService authorization = mock();
    private final TypeTransformerRegistry transformers = mock();
    private final ParticipantCheckInterceptor.Check<String> check = mock();
    private final ReaderInterceptorContext reader = mock();
    private final JsonObject body = mock();
    private final ParticipantCheckInterceptor<String> interceptor =
            new ParticipantCheckInterceptor<>("Checked", String.class, transformers, authorization, check);

    @BeforeEach
    void setUp() throws Exception {
        when(authorization.authorize(any(), anyString(), anyString(), any())).thenReturn(ServiceResult.success());
        when(transformers.transform(body, String.class)).thenReturn(Result.success("object"));
        when(check.apply(any(), any(), any())).thenReturn(List.of());
        when(reader.proceed()).thenReturn(body);
        when(reader.getAnnotations()).thenReturn(annotations("checked"));

        var path = new MultivaluedHashMap<String, String>();
        path.add("participantContextId", "ctx");
        path.add("id", "policy");
        UriInfo uri = mock();
        when(uri.getPathParameters()).thenReturn(path);
        ContainerRequestContext request = mock();
        when(request.getUriInfo()).thenReturn(uri);
        interceptor.filter(request);
        var property = ArgumentCaptor.forClass(Object.class);
        verify(request).setProperty(anyString(), property.capture());
        when(reader.getProperty(anyString())).thenReturn(property.getValue());
    }

    @Test
    void passesTheParticipantAndTheIdOfThePath() throws Exception {
        assertThat(interceptor.aroundReadFrom(reader)).isSameAs(body);
        verify(check).apply("ctx", "policy", "object");
    }

    @Test
    void violationsAreValidationFailures() {
        when(check.apply(any(), any(), any())).thenReturn(List.of(violation("wrong", "path")));

        assertThatThrownBy(() -> interceptor.aroundReadFrom(reader)).isInstanceOf(ValidationFailureException.class);
    }

    @Test
    void noCheckForACallerWithoutAccess() throws Exception {
        when(authorization.authorize(any(), anyString(), anyString(), any())).thenReturn(ServiceResult.unauthorized("no"));

        assertThat(interceptor.aroundReadFrom(reader)).isSameAs(body);
        verifyNoInteractions(check);
    }

    @Test
    void noCheckForOtherBodies() throws Exception {
        when(reader.getAnnotations()).thenReturn(annotations("query"));

        assertThat(interceptor.aroundReadFrom(reader)).isSameAs(body);
        verifyNoInteractions(check);
    }

    private static Annotation[] annotations(String method) throws NoSuchMethodException {
        return Api.class.getDeclaredMethod(method, JsonObject.class).getParameterAnnotations()[0];
    }

    private interface Api {
        void checked(@SchemaType(value = "Checked", version = "v4") JsonObject body);

        void query(@SchemaType(value = "QuerySpec", version = "v4") JsonObject body);
    }
}
