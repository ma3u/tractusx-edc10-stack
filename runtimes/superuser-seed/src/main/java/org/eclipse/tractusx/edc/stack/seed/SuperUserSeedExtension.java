package org.eclipse.tractusx.edc.stack.seed;

import org.eclipse.edc.identityhub.spi.participantcontext.IdentityHubParticipantContextService;
import org.eclipse.edc.identityhub.spi.participantcontext.model.KeyDescriptor;
import org.eclipse.edc.identityhub.spi.participantcontext.model.ParticipantManifest;
import org.eclipse.edc.runtime.metamodel.annotation.Inject;
import org.eclipse.edc.runtime.metamodel.annotation.Setting;
import org.eclipse.edc.spi.monitor.Monitor;
import org.eclipse.edc.spi.security.Vault;
import org.eclipse.edc.spi.system.ServiceExtension;
import org.eclipse.edc.spi.system.ServiceExtensionContext;

import java.util.Base64;
import java.util.List;
import java.util.Map;

/**
 * Seeds the "super-user" participant context with the admin scopes of the identity API and the issuer admin API, and
 * stores the configured API key for it. Local test stack only.
 */
public class SuperUserSeedExtension implements ServiceExtension {

    static final String SUPER_USER = "super-user";
    static final List<String> ADMIN_SCOPES = List.of("identity-api:admin", "issuer-admin-api:admin");

    @Setting(key = "edc.ih.api.superuser.key", description = "API key of the super-user: base64(super-user).<secret>", required = false)
    private String superUserApiKey;

    @Inject
    private IdentityHubParticipantContextService participantContextService;
    @Inject
    private Vault vault;
    @Inject
    private Monitor monitor;

    @Override
    public String name() {
        return "Super-user seed (local stack)";
    }

    @Override
    public void start() {
        if (superUserApiKey == null) {
            return;
        }
        var principal = new String(Base64.getDecoder().decode(superUserApiKey.split("\\.")[0]));
        if (!SUPER_USER.equals(principal)) {
            monitor.warning("edc.ih.api.superuser.key does not belong to '%s', not seeding".formatted(SUPER_USER));
            return;
        }
        if (participantContextService.getParticipantContext(SUPER_USER).succeeded()) {
            monitor.info("super-user already exists");
            return;
        }
        var manifest = ParticipantManifest.Builder.newInstance()
                .participantContextId(SUPER_USER)
                .did("did:web:" + SUPER_USER)
                .active(true)
                .scopes(ADMIN_SCOPES)
                .key(KeyDescriptor.Builder.newInstance()
                        // IdentityHub 1.0: the key id is a DID URL of the participant DID with a fragment
                        .keyId("did:web:" + SUPER_USER + "#" + SUPER_USER + "-key")
                        .privateKeyAlias(SUPER_USER + "-alias")
                        .keyGeneratorParams(Map.of("algorithm", "EdDSA", "curve", "Ed25519"))
                        .build())
                .build();
        participantContextService.createParticipantContext(manifest)
                .compose(response -> participantContextService.getParticipantContext(SUPER_USER))
                .onSuccess(pc -> {
                    vault.storeSecret(SUPER_USER, pc.getApiTokenAlias(), superUserApiKey);
                    monitor.info("super-user seeded with the configured API key");
                })
                .onFailure(f -> monitor.warning("could not seed super-user: " + f.getFailureDetail()));
    }
}
