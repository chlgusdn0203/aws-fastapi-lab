mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = {
      names = ["ap-northeast-2c", "ap-northeast-2a"]
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_ssm_parameter" {
    defaults = {
      value = "ami-0123456789abcdef0"
    }
  }
}

variables {
  aws_account_id = "000000000000"
  owner          = "local-test"
}

run "baseline_a" {
  command = plan

  assert {
    condition     = aws_instance.app.ami == "ami-0123456789abcdef0" && aws_instance.app.instance_type == "t3.micro"
    error_message = "A must use the AL2023 lookup and a t3.micro instance."
  }

  assert {
    condition     = aws_subnet.public.cidr_block == "10.42.1.0/24" && aws_subnet.public.availability_zone == "ap-northeast-2a" && !aws_subnet.public.map_public_ip_on_launch
    error_message = "The subnet must be deterministic and must not assign IPv4 addresses by default."
  }

  assert {
    condition     = aws_instance.app.associate_public_ip_address && aws_route.internet.destination_cidr_block == "0.0.0.0/0"
    error_message = "The instance requires a public IPv4 address and an internet route for SSM."
  }

  assert {
    condition = length(aws_security_group.app.ingress) == 0 && alltrue([
      for rule in aws_security_group.app.egress : rule.protocol == "tcp" && rule.from_port == 443 && rule.to_port == 443
    ]) && length(aws_security_group.app.egress) == 1
    error_message = "The instance must have no inbound access and exactly one HTTPS egress rule."
  }

  assert {
    condition     = aws_instance.app.metadata_options[0].http_tokens == "required" && aws_instance.app.metadata_options[0].http_put_response_hop_limit == 1 && aws_instance.app.credit_specification[0].cpu_credits == "standard"
    error_message = "The instance must require IMDSv2 and use standard CPU credits."
  }

  assert {
    condition     = aws_instance.app.root_block_device[0].encrypted && aws_instance.app.root_block_device[0].delete_on_termination && aws_instance.app.root_block_device[0].volume_type == "gp3" && aws_instance.app.root_block_device[0].volume_size == 12
    error_message = "The 12 GiB gp3 root volume must be encrypted and deleted on termination."
  }

  assert {
    condition     = aws_instance.app.volume_tags.Config == "A" && aws_instance.app.volume_tags.Project == "aws-fastapi-lab" && aws_instance.app.volume_tags.Env == "lab" && aws_instance.app.volume_tags.Owner == "local-test"
    error_message = "The root volume must carry the cost attribution tags."
  }

  assert {
    condition     = aws_iam_role_policy_attachment.ssm.policy_arn == "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore" && jsondecode(aws_iam_role.instance.assume_role_policy).Statement[0].Principal.Service == "ec2.amazonaws.com"
    error_message = "The EC2 instance role must trust EC2 and use the SSM core policy."
  }
}

run "pinned_ami" {
  command = plan

  variables {
    ami_id = "ami-0123456789abcdef1"
  }

  assert {
    condition     = length(data.aws_ssm_parameter.al2023) == 0 && aws_instance.app.ami == var.ami_id
    error_message = "A pinned AMI must bypass the rolling AMI lookup."
  }
}

run "reject_future_topology" {
  command = plan

  variables {
    configuration = "B"
  }

  expect_failures = [var.configuration]
}
