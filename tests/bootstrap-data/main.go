// Command bootstrap-data writes the cloud-init user data Cluster API's kubeadm
// bootstrap provider would give to a control plane node and a worker, using the
// provider's own code. It is built inside Cluster API's source tree
// (tests/bootstrap-data/default.nix).
//
// Usage: bootstrap-data <directory> <kubernetes version> <control plane address> <worker address>
package main

import (
	"fmt"
	"log"
	"os"
	"path/filepath"

	"github.com/blang/semver/v4"

	bootstrapv1 "sigs.k8s.io/cluster-api/api/bootstrap/kubeadm/v1beta2"
	"sigs.k8s.io/cluster-api/bootstrap/kubeadm/pkg/cloudinit"
	"sigs.k8s.io/cluster-api/bootstrap/kubeadm/pkg/types"
	"sigs.k8s.io/cluster-api/bootstrap/kubeadm/pkg/types/upstream"
	"sigs.k8s.io/cluster-api/util/secret"
)

const (
	tokenID     = "abcdef"
	tokenSecret = "0123456789abcdef"
)

// Tests may run without KVM, many times slower than a real node.
const slowSeconds = int32(1800)

func ptr[T any](v T) *T { return &v }

func timeouts() bootstrapv1.Timeouts {
	return bootstrapv1.Timeouts{
		ControlPlaneComponentHealthCheckSeconds: ptr(slowSeconds),
		KubeletHealthCheckSeconds:               ptr(slowSeconds),
		KubernetesAPICallSeconds:                ptr(slowSeconds),
		DiscoverySeconds:                        ptr(slowSeconds),
		TLSBootstrapSeconds:                     ptr(slowSeconds),
	}
}

// The name is the one Cluster API's templates use: cloud-init fills it in.
func registration(address string) bootstrapv1.NodeRegistrationOptions {
	return bootstrapv1.NodeRegistrationOptions{
		Name:             "{{ ds.meta_data.local_hostname }}",
		KubeletExtraArgs: []bootstrapv1.Arg{{Name: "node-ip", Value: ptr(address)}},
	}
}

func run(directory, version, controlPlane, worker string) error {
	parsed, err := semver.Parse(version)
	if err != nil {
		return err
	}
	endpoint := controlPlane + ":6443"

	cluster := &bootstrapv1.ClusterConfiguration{ControlPlaneEndpoint: endpoint}
	certificates := secret.NewCertificatesForInitialControlPlane(cluster)
	if err := certificates.Generate(); err != nil {
		return err
	}
	hashes, err := certificates.GetByPurpose(secret.ClusterCA).Hashes()
	if err != nil {
		return err
	}

	clusterYAML, err := types.MarshalClusterConfigurationForVersion(cluster, parsed, &upstream.AdditionalData{
		KubernetesVersion:                       ptr("v" + version),
		ClusterName:                             ptr("test"),
		DNSDomain:                               ptr("cluster.local"),
		PodSubnet:                               ptr("10.244.0.0/16"),
		ServiceSubnet:                           ptr("10.96.0.0/12"),
		ControlPlaneComponentHealthCheckSeconds: ptr(slowSeconds),
	})
	if err != nil {
		return err
	}
	initYAML, err := types.MarshalInitConfigurationForVersion(&bootstrapv1.InitConfiguration{
		BootstrapTokens: []bootstrapv1.BootstrapToken{{
			Token: bootstrapv1.BootstrapTokenString{ID: tokenID, Secret: tokenSecret},
		}},
		LocalAPIEndpoint: bootstrapv1.APIEndpoint{AdvertiseAddress: controlPlane, BindPort: 6443},
		NodeRegistration: registration(controlPlane),
		// Cilium replaces it (D15).
		SkipPhases: []string{"addon/kube-proxy"},
		Timeouts:   timeouts(),
	}, parsed)
	if err != nil {
		return err
	}
	controlPlaneData, err := cloudinit.NewInitControlPlane(&cloudinit.ControlPlaneInput{
		BaseUserData:         cloudinit.BaseUserData{KubernetesVersion: parsed},
		Certificates:         certificates,
		ClusterConfiguration: clusterYAML,
		InitConfiguration:    initYAML,
	})
	if err != nil {
		return err
	}

	joinYAML, err := types.MarshalJoinConfigurationForVersion(&bootstrapv1.JoinConfiguration{
		Discovery: bootstrapv1.Discovery{BootstrapToken: bootstrapv1.BootstrapTokenDiscovery{
			Token:             tokenID + "." + tokenSecret,
			APIServerEndpoint: endpoint,
			CACertHashes:      hashes,
		}},
		NodeRegistration: registration(worker),
		Timeouts:         timeouts(),
	}, parsed)
	if err != nil {
		return err
	}
	workerData, err := cloudinit.NewNode(&cloudinit.NodeInput{
		BaseUserData:      cloudinit.BaseUserData{KubernetesVersion: parsed},
		JoinConfiguration: joinYAML,
	})
	if err != nil {
		return err
	}

	for name, data := range map[string][]byte{"control": controlPlaneData, "worker": workerData} {
		if err := os.WriteFile(filepath.Join(directory, name), data, 0o644); err != nil {
			return err
		}
	}
	return nil
}

func main() {
	if len(os.Args) != 5 {
		log.Fatal(fmt.Sprintf("usage: %s <directory> <kubernetes version> <control plane address> <worker address>", os.Args[0]))
	}
	if err := run(os.Args[1], os.Args[2], os.Args[3], os.Args[4]); err != nil {
		log.Fatal(err)
	}
}
