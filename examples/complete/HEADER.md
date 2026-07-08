<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

Two security groups showing both membership modes (inline, where Terraform owns the full member
list, and separate, where each membership is its own resource), each owned by and containing the
identity running Terraform. Setting `enable_pim = true` adds PIM for Groups: a role-assignable
privileged group, a group made eligible for it, an eligibility schedule, and a role management
policy. PIM is off by default because it behaves inconsistently in fully automated runs. Microsoft
365 groups are not exercised here because they require a user owner. Run it with `just e2e
complete`, which applies the stack then always destroys it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)