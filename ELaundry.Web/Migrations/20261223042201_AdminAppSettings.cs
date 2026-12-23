using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace ELaundry.Web.Migrations
{
    /// <inheritdoc />
    public partial class AdminAppSettings : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<int>(
                name: "Care",
                table: "ShopRatings",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Service",
                table: "ShopRatings",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Speed",
                table: "ShopRatings",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "AdBannerAndroid",
                table: "PlatformSettings",
                type: "nvarchar(100)",
                maxLength: 100,
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "AdBannerIos",
                table: "PlatformSettings",
                type: "nvarchar(100)",
                maxLength: 100,
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "AdRewardedAndroid",
                table: "PlatformSettings",
                type: "nvarchar(100)",
                maxLength: 100,
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "AdRewardedIos",
                table: "PlatformSettings",
                type: "nvarchar(100)",
                maxLength: 100,
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "SupportEmail",
                table: "PlatformSettings",
                type: "nvarchar(200)",
                maxLength: 200,
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "SupportPhone",
                table: "PlatformSettings",
                type: "nvarchar(20)",
                maxLength: 20,
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "HeardFrom",
                table: "AspNetUsers",
                type: "nvarchar(20)",
                maxLength: 20,
                nullable: true);

            migrationBuilder.AddColumn<DateTime>(
                name: "JoinedOn",
                table: "AspNetUsers",
                type: "datetime2",
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "Care",
                table: "ShopRatings");

            migrationBuilder.DropColumn(
                name: "Service",
                table: "ShopRatings");

            migrationBuilder.DropColumn(
                name: "Speed",
                table: "ShopRatings");

            migrationBuilder.DropColumn(
                name: "AdBannerAndroid",
                table: "PlatformSettings");

            migrationBuilder.DropColumn(
                name: "AdBannerIos",
                table: "PlatformSettings");

            migrationBuilder.DropColumn(
                name: "AdRewardedAndroid",
                table: "PlatformSettings");

            migrationBuilder.DropColumn(
                name: "AdRewardedIos",
                table: "PlatformSettings");

            migrationBuilder.DropColumn(
                name: "SupportEmail",
                table: "PlatformSettings");

            migrationBuilder.DropColumn(
                name: "SupportPhone",
                table: "PlatformSettings");

            migrationBuilder.DropColumn(
                name: "HeardFrom",
                table: "AspNetUsers");

            migrationBuilder.DropColumn(
                name: "JoinedOn",
                table: "AspNetUsers");
        }
    }
}
