# GitLab's default agent image has no compiler, and one of our packages must be compiled.
FROM registry.gitlab.com/gitlab-org/duo-workflow/default-docker-image/workflow-generic-image:v0.4.11
USER root
RUN microdnf -y install make gcc-c++ && microdnf clean all
