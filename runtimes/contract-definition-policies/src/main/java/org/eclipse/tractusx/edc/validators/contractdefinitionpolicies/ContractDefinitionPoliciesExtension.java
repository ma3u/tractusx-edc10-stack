/*
 * Copyright (c) 2026 Bayerische Motoren Werke Aktiengesellschaft (BMW AG)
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

import org.eclipse.edc.api.auth.spi.AuthorizationService;
import org.eclipse.edc.connector.controlplane.api.management.contractdefinition.v5.ContractDefinitionApiV5Controller;
import org.eclipse.edc.connector.controlplane.api.management.policy.v5.PolicyDefinitionApiV5Controller;
import org.eclipse.edc.connector.controlplane.contract.spi.types.offer.ContractDefinition;
import org.eclipse.edc.connector.controlplane.policy.spi.PolicyDefinition;
import org.eclipse.edc.connector.controlplane.services.spi.contractdefinition.ContractDefinitionService;
import org.eclipse.edc.connector.controlplane.services.spi.policydefinition.PolicyDefinitionService;
import org.eclipse.edc.runtime.metamodel.annotation.Extension;
import org.eclipse.edc.runtime.metamodel.annotation.Inject;
import org.eclipse.edc.spi.system.ServiceExtension;
import org.eclipse.edc.spi.system.ServiceExtensionContext;
import org.eclipse.edc.transform.spi.TypeTransformerRegistry;
import org.eclipse.edc.web.spi.WebService;
import org.eclipse.edc.web.spi.configuration.ApiContext;

import static org.eclipse.edc.connector.controlplane.contract.spi.types.offer.ContractDefinition.CONTRACT_DEFINITION_TYPE_TERM;
import static org.eclipse.edc.connector.controlplane.policy.spi.PolicyDefinition.EDC_POLICY_DEFINITION_TYPE_TERM;

/**
 * The checks of the Tractus-X EDC extension "contract-definition-policies" for Management API v5 of EDC 1.0.
 * <p>
 * The original registers validators on the JsonObjectValidatorRegistry. Those see only the request body. In EDC 1.0
 * policies are looked up per participant context, which is in the path, so the checks run as a Jersey interceptor on
 * the two controllers instead.
 */
@Extension(ContractDefinitionPoliciesExtension.NAME)
public class ContractDefinitionPoliciesExtension implements ServiceExtension {

    public static final String NAME = "Tractus-X Contract Definition Policies";
    private static final String MANAGEMENT_API = "management-api";

    @Inject
    private WebService webService;
    @Inject
    private AuthorizationService authorizationService;
    @Inject
    private TypeTransformerRegistry transformerRegistry;
    @Inject
    private PolicyDefinitionService policyDefinitionService;
    @Inject
    private ContractDefinitionService contractDefinitionService;

    @Override
    public String name() {
        return NAME;
    }

    @Override
    public void initialize(ServiceExtensionContext context) {
        var checks = new PolicyKindChecks(policyDefinitionService, contractDefinitionService);
        var transformers = transformerRegistry.forContext(MANAGEMENT_API);

        webService.registerDynamicResource(ApiContext.MANAGEMENT, ContractDefinitionApiV5Controller.class,
                new ParticipantCheckInterceptor<>(CONTRACT_DEFINITION_TYPE_TERM, ContractDefinition.class, transformers, authorizationService,
                        (participantContextId, pathId, definition) -> checks.contractDefinition(participantContextId, definition)));
        webService.registerDynamicResource(ApiContext.MANAGEMENT, PolicyDefinitionApiV5Controller.class,
                new ParticipantCheckInterceptor<>(EDC_POLICY_DEFINITION_TYPE_TERM, PolicyDefinition.class, transformers, authorizationService,
                        // an update without an @id in the body takes the id from the path
                        (participantContextId, pathId, definition) -> checks.policyDefinition(participantContextId, pathId != null ? pathId : definition.getId(), definition.getPolicy())));
    }
}
