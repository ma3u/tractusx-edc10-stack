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
import org.eclipse.edc.connector.controlplane.services.spi.contractdefinition.ContractDefinitionService;
import org.eclipse.edc.connector.controlplane.services.spi.policydefinition.PolicyDefinitionService;
import org.eclipse.edc.policy.model.Action;
import org.eclipse.edc.policy.model.Policy;
import org.eclipse.edc.policy.model.Rule;
import org.eclipse.edc.spi.query.QuerySpec;
import org.eclipse.edc.validator.spi.Violation;

import java.util.ArrayList;
import java.util.Collection;
import java.util.List;
import java.util.Objects;
import java.util.Set;
import java.util.stream.Collectors;
import java.util.stream.Stream;

import static org.eclipse.edc.participantcontext.spi.types.ParticipantResource.filterByParticipantContextId;
import static org.eclipse.edc.spi.query.Criterion.criterion;
import static org.eclipse.edc.validator.spi.Violation.violation;

/**
 * An access policy has the Catena-X action "access", a contract policy the ODRL action "use", and a policy that a
 * contract definition references doesn't switch between the two. The rules and messages are those of Tractus-X EDC.
 */
class PolicyKindChecks {

    static final String ACTION_ACCESS = "https://w3id.org/catenax/2025/9/policy/access";
    static final String ACTION_USAGE = "http://www.w3.org/ns/odrl/2/use";

    private final PolicyDefinitionService policyDefinitionService;
    private final ContractDefinitionService contractDefinitionService;

    PolicyKindChecks(PolicyDefinitionService policyDefinitionService, ContractDefinitionService contractDefinitionService) {
        this.policyDefinitionService = policyDefinitionService;
        this.contractDefinitionService = contractDefinitionService;
    }

    List<Violation> contractDefinition(String participantContextId, ContractDefinition definition) {
        var violations = new ArrayList<Violation>();
        violations.addAll(hasAction(participantContextId, definition.getAccessPolicyId(), ACTION_ACCESS, "accessPolicyId"));
        violations.addAll(hasAction(participantContextId, definition.getContractPolicyId(), ACTION_USAGE, "contractPolicyId"));
        return violations;
    }

    List<Violation> policyDefinition(String participantContextId, String policyId, Policy policy) {
        var stored = policyDefinitionService.findById(participantContextId, policyId);
        if (stored == null || actions(stored.getPolicy()).equals(actions(policy))) {
            return List.of();
        }
        for (var field : List.of("accessPolicyId", "contractPolicyId")) {
            var query = QuerySpec.Builder.newInstance()
                    .filter(criterion(field, "=", policyId))
                    .filter(filterByParticipantContextId(participantContextId))
                    .limit(1)
                    .build();
            var referencing = contractDefinitionService.search(query);
            if (referencing.failed()) {
                return List.of(violation(referencing.getFailureDetail(), "@id"));
            }
            if (!referencing.getContent().isEmpty()) {
                return List.of(violation("Changing the policy type is forbidden if a contract definition references the policy definition.", "@id"));
            }
        }
        return List.of();
    }

    private List<Violation> hasAction(String participantContextId, String policyId, String expected, String path) {
        var definition = policyDefinitionService.findById(participantContextId, policyId);
        if (definition == null) {
            return List.of(violation("Policy with ID '%s' does not exist".formatted(policyId), path));
        }
        var matches = definition.getPolicy().getPermissions().stream()
                .allMatch(permission -> permission.getAction() != null && expected.equals(permission.getAction().getType()));
        return matches ? List.of() : List.of(violation("Policy '%s' does not have the expected permission action '%s'".formatted(policyId, expected), path));
    }

    /** The actions of all rules. As in Tractus-X EDC, a policy without any counts as an access policy. */
    private static Set<String> actions(Policy policy) {
        var actions = Stream.<List<? extends Rule>>of(policy.getPermissions(), policy.getProhibitions(), policy.getObligations())
                .flatMap(Collection::stream)
                .map(Rule::getAction)
                .filter(Objects::nonNull)
                .map(Action::getType)
                .collect(Collectors.toSet());
        return actions.isEmpty() ? Set.of(ACTION_ACCESS) : actions;
    }
}
