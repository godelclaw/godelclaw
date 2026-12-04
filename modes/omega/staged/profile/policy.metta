

(= (securityPolicyPath) (empty))

(= (applySecurityPolicy)
   (progn (log INFO "policy" "Configuring security policy")
          (omega.configure securityPolicyPath "./repos/Omega/profile/policy.yaml")
          (py.returned (call.policy.apply_security_policy (securityPolicyPath)))
          True))
