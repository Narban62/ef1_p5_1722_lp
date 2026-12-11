
provider "aws" {
  region = "us-east-1"
}
resource "aws_security_group" "SG-EC2" {
  name        = "mi-sg-ec2-terraform"
  description = "regla de seguridad para prueba ec2"
  vpc_id      = "vpc-00344cfd6c2e4f068"
}

resource "aws_security_group" "SG-ELB" {
  name        = "mi-sg-elb-terraform"
  description = "regla de seguridad para prueba elb"
  vpc_id      = "vpc-00344cfd6c2e4f068"
}

resource "aws_vpc_security_group_ingress_rule" "http_ingress_ec2" {
  security_group_id            = aws_security_group.SG-EC2.id
  referenced_security_group_id = aws_security_group.SG-ELB.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

resource "aws_vpc_security_group_egress_rule" "internet_egress_ec2" {
  security_group_id = aws_security_group.SG-EC2.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "http_ingress_elb" {
  security_group_id = aws_security_group.SG-ELB.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "http_egress_elb" {
  security_group_id            = aws_security_group.SG-ELB.id
  referenced_security_group_id = aws_security_group.SG-EC2.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

resource "aws_instance" "mi-instancia-ec2" {
  count                         = 3
  ami                           = "ami-00be561c77abfcb70"
  instance_type                 = "t2.medium"
  key_name                      = "mi-segunda-llaves"
  vpc_security_group_ids        = [aws_security_group.SG-EC2.id]

  tags = {
    Name = "EC2 - ${count.index + 1}"
  }

  user_data = <<-EOF
    #!/bin/bash
    set -euxo pipefail

    dnf install -y httpd
    dnf install -y git
    systemctl enable --now httpd

    git clone "https://github.com/edison-89/app-web-cloud.git
    cp -r 
    echo 

    sed -i "s/HOSTNAME/$(hostname)/g" /var/www/html/index.html
    systemctl restart httpd
  EOF
}

resource "aws_lb" "mi-alb" {
  name               = "mi-alb-prueba"
  internal           = false
  load_balancer_type = "application"
  ip_address_type    = "ipv4"
  security_groups    = [aws_security_group.SG-ELB.id]
  subnets            = []
}

resource "aws_lb_target_group" "mi-target-group" {
  name                         = "mi-target-group-terraform"
  port                         = 80
  protocol                     = "HTTP"
  protocol_version             = "HTTP1"
  target_type                  = "instance"
  vpc_id                       = "vpc-00344cfd6c2e4f068"
  load_balancing_algorithm_type = "round_robin"

  health_check {
    enabled             = true
    protocol            = "HTTP"
    port                = "traffic-port"
    path                = "/health.html"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 3
    unhealthy_threshold = 3
    matcher             = "200"
  }

  tags = {
    Name = "mi-target-group-terraform"
  }
}

resource "aws_lb_target_group_attachment" "mi-target-group-attachment" {
  count            = length(aws_instance.mi-instancia-ec2)
  target_group_arn = aws_lb_target_group.mi-target-group.arn
  target_id        = aws_instance.mi-instancia-ec2[count.index].id
  port             = 80
}

resource "aws_lb_listener" "mi-listener" {
  load_balancer_arn = aws_lb.mi-alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.mi-target-group.arn
  }
}