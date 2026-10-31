# network.tf — VPC, subnets, Internet Gateway, NAT Gateways and route tables.
#
# Architecture:
#   Public subnets  → Internet-facing ALB
#   Private subnets → ECS Fargate tasks (no public IP)
#
# Two Availability Zones provide high availability.
# Two NAT Gateways (one per AZ) ensure private subnets stay available if one
# AZ goes down. Cost note: each NAT Gateway costs roughly $32/month plus data
# charges. For a lower-cost development setup, reduce to a single NAT Gateway
# by setting all private route tables to use nat_gateway_id = aws_nat_gateway.main[0].id.
# A single NAT Gateway creates an AZ dependency: if the NAT Gateway's AZ
# becomes unavailable, tasks in other AZs lose outbound internet access.

# ---------------------------------------------------------------------------
# VPC
# ---------------------------------------------------------------------------

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.project}-${var.environment}-vpc" }
}

# ---------------------------------------------------------------------------
# Internet Gateway
# ---------------------------------------------------------------------------

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${var.project}-${var.environment}-igw" }
}

# ---------------------------------------------------------------------------
# Subnets
# ---------------------------------------------------------------------------

# Public subnets — one per AZ, host the ALB
resource "aws_subnet" "public" {
  count             = length(var.public_subnet_cidrs)
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.public_subnet_cidrs[count.index]
  availability_zone = var.availability_zones[count.index]

  map_public_ip_on_launch = true

  tags = { Name = "${var.project}-${var.environment}-public-${count.index + 1}" }
}

# Private subnets — one per AZ, host ECS Fargate tasks
resource "aws_subnet" "private" {
  count             = length(var.private_subnet_cidrs)
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.private_subnet_cidrs[count.index]
  availability_zone = var.availability_zones[count.index]

  # ECS tasks must not receive public IP addresses
  map_public_ip_on_launch = false

  tags = { Name = "${var.project}-${var.environment}-private-${count.index + 1}" }
}

# ---------------------------------------------------------------------------
# NAT Gateways — one per AZ for high availability
# ---------------------------------------------------------------------------

resource "aws_eip" "nat" {
  count  = length(var.public_subnet_cidrs)
  domain = "vpc"

  depends_on = [aws_internet_gateway.main]

  tags = { Name = "${var.project}-${var.environment}-nat-eip-${count.index + 1}" }
}

resource "aws_nat_gateway" "main" {
  count         = length(var.public_subnet_cidrs)
  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id

  depends_on = [aws_internet_gateway.main]

  tags = { Name = "${var.project}-${var.environment}-nat-${count.index + 1}" }
}

# ---------------------------------------------------------------------------
# Route tables
# ---------------------------------------------------------------------------

# Single public route table — all public subnets share one default route to IGW
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = { Name = "${var.project}-${var.environment}-public-rt" }
}

resource "aws_route_table_association" "public" {
  count          = length(aws_subnet.public)
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# One private route table per AZ — each points to its own NAT Gateway.
# This keeps private traffic in the same AZ, reducing cross-AZ data transfer costs
# and maintaining availability if one NAT Gateway or AZ becomes unhealthy.
resource "aws_route_table" "private" {
  count  = length(aws_subnet.private)
  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.main[count.index].id
  }

  tags = { Name = "${var.project}-${var.environment}-private-rt-${count.index + 1}" }
}

resource "aws_route_table_association" "private" {
  count          = length(aws_subnet.private)
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}
