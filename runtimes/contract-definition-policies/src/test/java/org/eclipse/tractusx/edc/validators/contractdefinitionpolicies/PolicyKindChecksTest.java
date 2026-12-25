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

import org.eclipse.edc.connector.controlplane.contract.spi.types.offer.ContractDefinition;
import org.eclipse.edc.connector.controlplane.policy.spi.PolicyDefinition;
import org.eclipse.edc.connector.controlplane.services.spi.contractdefinition.ContractDefinitionService;
import org.eclipse.edc.connector.controlplane.services.spi.policydefinition.PolicyDefinitionService;
import org.eclipse.edc.policy.model.Action;
import org.eclipse.edc.policy.model.Permission;
import org.eclipse.edc.policy.model.Policy;
import org.eclipse.edc.spi.query.QuerySpec;
import org.eclipse.edc.spi.result.ServiceResult;
import org.eclipse.edc.validator.spi.Violation;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.eclipse.tractusx.edc.validators.contractdefinitionpolicies.PolicyKindChecks.ACTION_ACCESS;
import static org.eclipse.tractusx.edc.validators.contractdefinitionpolicies.PolicyKindChecks.ACTION_USAGE;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

class PolicyKindChecksTest {

    private final PolicyDefinitionService policies = mock();
    private final ContractDefinitionService contractDefinitions = mock();
    private final PolicyKindChecks checks = new PolicyKindChecks(policies, contractDefinitions);

    @BeforeEach
    void setUp() {
        store("ctx", "access", ACTION_ACCESS);
        store("ctx", "usage", ACTION_USAGE);
        when(contractDefinitions.search(any())).thenReturn(ServiceResult.success(List.of()));
    }

    @Test
    void contractDefinition_withTheRightKinds() {
        assertThat(checks.contractDefinition("ctx", contractDefinition("access", "usage"))).isEmpty();
    }

    @Test
    void contractDefinition_withTheWrongKinds() {
        assertThat(checks.contractDefinition("ctx", contractDefinition("usage", "access"))).extracting(Violation::message).containsExactly(
                "Policy 'usage' does not have the expected permission action '%s'".formatted(ACTION_ACCESS),
                "Policy 'access' does not have the expected permission action '%s'".formatted(ACTION_USAGE));
    }

    @Test
    void contractDefinition_doesNotSeeThePoliciesOfAnotherParticipant() {
        assertThat(checks.contractDefinition("other", contractDefinition("access", "usage"))).extracting(Violation::message).containsExactly(
                "Policy with ID 'access' does not exist", "Policy with ID 'usage' does not exist");
    }

    @Test
    void policyDefinition_newOrUnchangedKind() {
        assertThat(checks.policyDefinition("ctx", "new", policy(ACTION_USAGE))).isEmpty();
        assertThat(checks.policyDefinition("ctx", "usage", policy(ACTION_USAGE))).isEmpty();
        verifyNoInteractions(contractDefinitions);
    }

    @Test
    void policyDefinition_changedKind_notReferenced() {
        assertThat(checks.policyDefinition("ctx", "usage", policy(ACTION_ACCESS))).isEmpty();
    }

    @Test
    void policyDefinition_changedKind_referenced() {
        when(contractDefinitions.search(any())).thenReturn(ServiceResult.success(List.of(contractDefinition("access", "usage"))));

        assertThat(checks.policyDefinition("ctx", "usage", policy(ACTION_ACCESS))).extracting(Violation::message)
                .containsExactly("Changing the policy type is forbidden if a contract definition references the policy definition.");

        var query = ArgumentCaptor.forClass(QuerySpec.class);
        verify(contractDefinitions).search(query.capture());
        assertThat(query.getValue().getFilterExpression()).anySatisfy(c -> {
            assertThat(c.getOperandLeft()).isEqualTo("participantContextId");
            assertThat(c.getOperandRight()).isEqualTo("ctx");
        });
    }

    @Test
    void policyDefinition_searchFails() {
        when(contractDefinitions.search(any())).thenReturn(ServiceResult.badRequest("search failed"));

        assertThat(checks.policyDefinition("ctx", "usage", policy(ACTION_ACCESS))).extracting(Violation::message).containsExactly("search failed");
    }

    private void store(String participantContextId, String id, String action) {
        when(policies.findById(participantContextId, id)).thenReturn(PolicyDefinition.Builder.newInstance()
                .id(id).participantContextId(participantContextId).policy(policy(action)).build());
    }

    private Policy policy(String action) {
        return Policy.Builder.newInstance()
                .permission(Permission.Builder.newInstance().action(Action.Builder.newInstance().type(action).build()).build())
                .build();
    }

    private ContractDefinition contractDefinition(String accessPolicyId, String contractPolicyId) {
        return ContractDefinition.Builder.newInstance().id("definition").participantContextId("ctx")
                .accessPolicyId(accessPolicyId).contractPolicyId(contractPolicyId).build();
    }
}
