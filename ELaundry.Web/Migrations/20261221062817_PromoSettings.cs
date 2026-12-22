using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace ELaundry.Web.Migrations
{
    /// <inheritdoc />
    public partial class PromoSettings : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "PromoSettings",
                columns: table => new
                {
                    Id = table.Column<int>(type: "int", nullable: false),
                    PicksOn = table.Column<bool>(type: "bit", nullable: false),
                    CombosOn = table.Column<bool>(type: "bit", nullable: false),
                    DealsOn = table.Column<bool>(type: "bit", nullable: false),
                    GameOn = table.Column<bool>(type: "bit", nullable: false),
                    GameTitle = table.Column<string>(type: "nvarchar(80)", maxLength: 80, nullable: false),
                    GameText = table.Column<string>(type: "nvarchar(200)", maxLength: 200, nullable: true),
                    GameLink = table.Column<string>(type: "nvarchar(1000)", maxLength: 1000, nullable: true),
                    GameAndroidLink = table.Column<string>(type: "nvarchar(1000)", maxLength: 1000, nullable: true),
                    AppAdsOn = table.Column<bool>(type: "bit", nullable: false),
                    WebAdsOn = table.Column<bool>(type: "bit", nullable: false),
                    UpdatedOn = table.Column<DateTime>(type: "datetime2", nullable: true),
                    UpdatedBy = table.Column<string>(type: "nvarchar(450)", maxLength: 450, nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_PromoSettings", x => x.Id);
                });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "PromoSettings");
        }
    }
}
